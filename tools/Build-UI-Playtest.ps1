[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Engine,
    [string]$OutputName = 'Blackward-0.5.5-Windows'
)
$ErrorActionPreference = 'Stop'
if ($OutputName -notmatch '^[a-zA-Z0-9_.-]+$' -or $OutputName -in @('.','..')) { throw 'Use a simple release folder name.' }
$projectRoot = Split-Path -Parent $PSScriptRoot
$buildRoot = Join-Path $projectRoot 'build'
$releaseFolder = Join-Path $buildRoot $OutputName
$archive = Join-Path $buildRoot ($OutputName + '.zip')
if ((Test-Path -LiteralPath $releaseFolder) -or (Test-Path -LiteralPath $archive)) { throw 'This release already exists; choose a new OutputName to preserve it.' }
if (!(Test-Path -LiteralPath $Engine -PathType Leaf)) { throw 'Godot executable not found.' }
New-Item -ItemType Directory -Path $releaseFolder -Force | Out-Null
$pack = Join-Path $releaseFolder 'Blackward.pck'
$exportLog = Join-Path $projectRoot '.godot\ui-export.log'
$errorLog = Join-Path $projectRoot '.godot\ui-export-errors.log'
New-Item -ItemType Directory -Path (Split-Path -Parent $exportLog) -Force | Out-Null
$exportProcess = Start-Process -FilePath $Engine -ArgumentList @('--headless','--path',('"'+$projectRoot+'"'),'--editor','--export-pack','"Windows Desktop"',('"'+$pack+'"')) -WindowStyle Hidden -PassThru -Wait -RedirectStandardOutput $exportLog -RedirectStandardError $errorLog
Get-Content -LiteralPath $exportLog | Write-Output
Get-Content -LiteralPath $errorLog | Write-Output
if ($exportProcess.ExitCode -ne 0 -or !(Test-Path -LiteralPath $pack)) { throw 'Game pack export failed.' }
Copy-Item -LiteralPath $Engine -Destination (Join-Path $releaseFolder 'Godot.exe')
foreach ($name in @('CREDITS.txt','GODOT-LICENSE.txt','GODOT-COPYRIGHT.txt')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot $name) -Destination $releaseFolder
}
foreach ($name in @('cormorantgaramond-OFL.txt','inter-OFL.txt','oswald-OFL.txt')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot ('assets\ui\fonts\'+$name)) -Destination $releaseFolder
}
@'
@echo off
setlocal
cd /d "%~dp0"
"%~dp0Godot.exe" --main-pack "%~dp0Blackward.pck"
'@ | Set-Content -LiteralPath (Join-Path $releaseFolder 'Play.cmd') -Encoding ascii
@'
BLACKWARD / WINDOWS PLAYTEST

Extract the entire ZIP, then open Play.cmd. No browser is needed.
Choose The Wards or The Field on the main menu, then Play.
Use the mouse, arrow keys + Enter, or Xbox D-pad + A in menus.
Escape / Start pauses. Controls includes help and controller settings.

The same menu includes Multiplayer for shared rooms, hosting, joining and
local split-screen Field play. Use Play.cmd for every mode.

The Field now opens with a hare that waits for your first few steps before
leaping at your face. Some treeline zombies rush when you get close.
Three infected enter the chapel after you switch on the breaker; two more
flank from the far side when you leave. The samurai pursues you much farther
along the chapel trail and reacts to being shot, keeping its fast sprints
and sword swings. Each hare has a 10% chance to drop supplies.

The darker Field nights, ordinary leaping hares and extinguished dead eyes
from v0.5.4 remain. Player footsteps stay silent in both maps, and frag
explosions retain their larger flash, debris and smoke burst.
Frag damage, blast radius and recharge are unchanged.
Both maps retain the compact horror HUD, illustrated main menu, darker
minimaps, clean pause menu, health pouches and ammo cases. The original
Wards layout and enemy balance are unchanged.
Health restores up to 24 HP; ammo gives 6 shells and 25 rifle rounds.

The original builds are preserved separately. See included credits and licenses.
'@ | Set-Content -LiteralPath (Join-Path $releaseFolder 'PLAYTEST.txt') -Encoding ascii
Compress-Archive -Path (Join-Path $releaseFolder '*') -DestinationPath $archive -CompressionLevel Optimal
Write-Output "Windows playtest ready: $archive"
