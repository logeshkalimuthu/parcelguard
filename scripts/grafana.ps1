$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$env:GF_PATHS_PROVISIONING = "$PWD\monitoring\provisioning"
$env:PG_DASHBOARDS = "$PWD\monitoring"
$env:GF_SERVER_HTTP_ADDR = '127.0.0.1'
$env:GF_SERVER_HTTP_PORT = '3030'
$env:GF_ANALYTICS_REPORTING_ENABLED='false'
$env:GF_ANALYTICS_CHECK_FOR_UPDATES='false'
$env:GF_PLUGINS_PREINSTALL_DISABLED='true'
$env:GF_AUTH_ANONYMOUS_ENABLED='true'
$env:GF_AUTH_ANONYMOUS_ORG_ROLE='Viewer'
$env:GF_SECURITY_ADMIN_PASSWORD=[guid]::NewGuid().ToString('N')
$env:GF_USERS_ALLOW_SIGN_UP='false'
$env:GF_PATHS_DATA="$PWD\.tools\grafana-data"
New-Item -ItemType Directory $env:GF_PATHS_DATA -Force | Out-Null
$env:GF_PATHS_LOGS="$PWD\tmp"
$grafana = Get-ChildItem .tools -Directory -Filter 'grafana-1*' | Sort-Object Name -Descending | Select-Object -First 1
& "$($grafana.FullName)\bin\grafana.exe" server --homepath $grafana.FullName
