[CmdletBinding()]
param([string]$Python = 'C:/Users/chees/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe')
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$root = Join-Path $project 'build/web'
if (!(Test-Path -LiteralPath (Join-Path $root 'mobile/index.html'))) { throw 'Publish the mobile export into build/web/mobile first.' }
if (!(Test-Path -LiteralPath $Python)) { throw 'Pass -Python with a Python 3.10+ executable.' }
try {
    $existing = Invoke-WebRequest -Uri 'http://127.0.0.1:8776/mobile/' -UseBasicParsing -TimeoutSec 2
    if ($existing.StatusCode -eq 200 -and $existing.Content.Contains('Mobile playtest')) {
        Write-Output 'Already running: https://blackward.saganweb.com/mobile/'
        return
    }
} catch { }
$logs = Join-Path $project 'build/mobile-server'
New-Item -ItemType Directory -Path $logs -Force | Out-Null
$process = Start-Process -FilePath $Python -ArgumentList @(('"'+(Join-Path $PSScriptRoot 'serve-mobile.py')+'"'),'--port','8776','--root',('"'+$root+'"')) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logs 'server.log') -RedirectStandardError (Join-Path $logs 'server-errors.log')
Start-Sleep -Milliseconds 700
if ($process.HasExited) { throw ('Web origin did not start. See '+(Join-Path $logs 'server-errors.log')) }
$process.Id | Set-Content -LiteralPath (Join-Path $logs 'server.pid')
$response = Invoke-WebRequest -Uri 'http://127.0.0.1:8776/mobile/' -UseBasicParsing -TimeoutSec 5
if (!$response.Content.Contains('Mobile playtest')) { throw 'Origin responded with a different page.' }
Write-Output 'Running: https://blackward.saganweb.com/mobile/ (keep this PC and its existing tunnel running).'
