$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$env:PG_SOURCE = "$PWD"
$env:JENKINS_HOME = "$PWD\.tools\controller"
$env:Path = "$PWD\.tools\bin;$PWD\.tools\go\bin;$PWD\.tools\windows-amd64;$HOME\go\bin;$env:Path"
$init = Join-Path $env:JENKINS_HOME 'init.groovy.d'
New-Item -ItemType Directory $init -Force | Out-Null
Copy-Item jenkins/init.groovy "$init/parcelguard.groovy" -Force
if (!(Test-Path .tools/controller/operator.txt)) {
  [guid]::NewGuid().ToString('N') | Set-Content .tools/controller/operator.txt
}
$env:PG_JENKINS_PASSWORD=(Get-Content .tools/controller/operator.txt -Raw).Trim()
& .tools/jre/bin/java -Xmx768m "-Djenkins.install.runSetupWizard=false" -jar .tools/jenkins.war --httpListenAddress=127.0.0.1 --httpPort=8181
