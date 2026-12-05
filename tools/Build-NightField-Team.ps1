[CmdletBinding()]
param([string]$Engine = $env:GODOT_BIN)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$bundled = Join-Path $root 'build\NightField-Playtest\Godot.exe'
if (!$Engine) {
    $cli = Get-Command godot -CommandType Application -ErrorAction SilentlyContinue
    if ($cli) { $Engine = $cli.Source } else { $Engine = $bundled }
}
$folder = Join-Path $root 'build\NightField-Team-Playtest'
$build = Split-Path -Parent $folder
[IO.Directory]::CreateDirectory($folder) | Out-Null
$work = Join-Path $root ('.godot\team-pack-' + [guid]::NewGuid())
[IO.Directory]::CreateDirectory($work) | Out-Null
$files = @('Blackward.pck','Godot.exe','Play.cmd','PLAYTEST.txt','CREDITS.txt','GODOT-LICENSE.txt','GODOT-COPYRIGHT.txt')
try {
    $pack = Join-Path $work 'Blackward.pck'
    & $Engine --headless --path $root --editor --export-pack 'Windows Desktop' $pack
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $pack)) { throw 'Could not export the game pack.' }
    Copy-Item -LiteralPath $bundled -Destination (Join-Path $work 'Godot.exe')
    foreach ($name in @('CREDITS.txt','GODOT-LICENSE.txt','GODOT-COPYRIGHT.txt')) {
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $work
    }
    @"
@echo off
setlocal
cd /d "%~dp0"
"%~dp0Godot.exe" --main-pack "%~dp0Blackward.pck"
"@ | Set-Content -LiteralPath (Join-Path $work 'Play.cmd') -Encoding ascii
    @"
BLACKWARD / NIGHT FIELD TEAM PLAYTEST

Extract the folder and open Play.cmd. Choose Night Field for offline solo play.
To host, choose Play with friends (Y), then Host on this PC. Share the host
address and the invite code shown in your game privately with your friends.
To join, choose Play with friends and enter the address and code from your host.
All players need the same build. Keep the host open throughout the session.

Restore the chapel breaker, head outside, defeat the samurai and reach the relay.
Stand beside a downed teammate for two seconds to revive them.
"@ | Set-Content -LiteralPath (Join-Path $work 'PLAYTEST.txt') -Encoding ascii
    $inputs = @($files | ForEach-Object { Join-Path $work $_ })
    $candidate = Join-Path $work 'Blackward-Night-Field-Team-Windows.zip'
    Compress-Archive -LiteralPath $inputs -DestinationPath $candidate -CompressionLevel Optimal
    foreach ($file in $inputs) { Copy-Item -LiteralPath $file -Destination $folder -Force }
    $release = Join-Path $build 'Blackward-Night-Field-Team-Windows.zip'
    if (Test-Path -LiteralPath $release) { [IO.File]::Replace($candidate,$release,(Join-Path $work 'previous.zip')) }
    else { [IO.File]::Move($candidate,$release) }
    Write-Host "Windows playtest ready: $release"
} finally {
    # Remove only files this invocation created in its private staging folder.
    foreach ($name in ($files + 'Blackward-Night-Field-Team-Windows.zip' + 'previous.zip')) {
        $file = Join-Path $work $name
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work }
}
