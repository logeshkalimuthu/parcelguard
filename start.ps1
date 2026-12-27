# Portable Windows launcher. Installs only missing binaries under .tools.
param([switch]$Monitoring,[switch]$VerifyOnly)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force .tools,bin,tmp | Out-Null
$env:Path="$PWD\.tools\go\bin;$PWD\.tools\bin;$PWD\.tools\prometheus-3.17.0.windows-amd64;$env:Path"
function Install-ParcelArchive([string]$Name,[string]$Url,[string]$Digest) {
    $zip=".tools\$Name.zip"
    if (!(Test-Path $zip) -or (Get-FileHash $zip).Hash -ne $Digest) {
        curl.exe -fsSL --retry 3 $Url -o $zip
        if ($LASTEXITCODE) {throw "Download failed for $Name"}
    }
    if ((Get-FileHash $zip).Hash -ne $Digest) { throw "Checksum mismatch for $Name" }
    tar.exe -xf $zip -C .tools
    if ($LASTEXITCODE) {throw "Unpacking failed for $Name"}
}
if (!(Get-Command go -ErrorAction SilentlyContinue)){
    Install-ParcelArchive go 'https://go.dev/dl/go1.27.5.windows-amd64.zip' 'd32fac0b088b92c35df5c230fd5e8a71f3b68c5196c5c53dd349cbcb989e1847'
}
go version
go test ./...
if ($LASTEXITCODE) {throw 'Go tests failed'}
if ($Monitoring) {
    if (!(Get-Command prometheus -ErrorAction SilentlyContinue)){
        Install-ParcelArchive prom 'https://github.com/prometheus/prometheus/releases/download/v3.17.0/prometheus-3.17.0.windows-amd64.zip' '855e5b8faef5b332da9ee49dd18cb14eaa8e215cdccf0a7e54c3f24cec39f3d9'
    }
    if (!(Test-Path .tools/grafana-13.4.1/bin/grafana.exe)){
        Install-ParcelArchive grafana 'https://dl.grafana.com/oss/release/grafana-13.4.1.windows-amd64.zip' '044ba2ec9ec8c8edaafe900b33350ab72fcfa4fc134e7b2f7acd03efa3533854'
    }
    promtool check config monitoring/prometheus.yml
    if ($LASTEXITCODE) {throw 'Prometheus config rejected'}
    promtool test rules monitoring/test.yml
    if ($LASTEXITCODE) {throw 'Alert tests failed'}
}
if ($VerifyOnly) {return}
function Test-ParcelEndpoint([string]$Url,[string]$Match){
    try {return (Invoke-WebRequest $Url -UseBasicParsing -TimeoutSec 2).Content -match $Match}
    catch {return $false}
}
if (!(Test-ParcelEndpoint 'http://127.0.0.1:8080/api/info' '"release"')){
    go build -trimpath -o bin/parcelguard.exe .
    if ($LASTEXITCODE) {throw 'Build failed'}
    Start-Process -FilePath "$PWD\bin\parcelguard.exe" -WindowStyle Hidden -RedirectStandardOutput tmp/quotes.log -RedirectStandardError tmp/quotes.err
}
if ($Monitoring){
    if (!(Test-ParcelEndpoint 'http://127.0.0.1:9090/-/ready' 'Ready')){
        Start-Process -FilePath (Get-Command prometheus).Source -WindowStyle Hidden -ArgumentList '--web.listen-address=127.0.0.1:9090 --config.file=monitoring/prometheus.yml --storage.tsdb.path=.tools/prom-data --storage.tsdb.retention.time=6h' -RedirectStandardError tmp/prometheus.log
    }
    if (!(Test-ParcelEndpoint 'http://127.0.0.1:3030/api/health' 'database')){
        Start-Process -FilePath (Get-Process -Id $PID).Path -WindowStyle Hidden -ArgumentList '-NoProfile -File scripts/grafana.ps1' -RedirectStandardOutput tmp/grafana.log -RedirectStandardError tmp/grafana.err
    }
}
function Wait-ParcelEndpoint([string]$Url,[string]$Match){
    for($i=0;$i -lt 90;$i++){
        if(Test-ParcelEndpoint $Url $Match){Write-Output "Ready $Url";return}
        Start-Sleep -Seconds 1
    }
    throw "Service unavailable at $Url. Inspect tmp logs."
}
Wait-ParcelEndpoint 'http://127.0.0.1:8080/' 'ParcelGuard'
if ($Monitoring){
    Wait-ParcelEndpoint 'http://127.0.0.1:9090/-/ready' 'Ready'
    Wait-ParcelEndpoint 'http://127.0.0.1:3030/api/dashboards/uid/parcelguard' 'ParcelGuard'
    Write-Output 'Grafana http://127.0.0.1:3030/d/parcelguard/shipping'
}
