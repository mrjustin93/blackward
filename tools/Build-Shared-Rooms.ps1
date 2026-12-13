[CmdletBinding()]
param(
    [string]$Engine = '',
    [string]$OutputName = ('Blackward-Shared-Rooms-'+(Get-Date -Format 'yyyyMMdd-HHmmss')),
    [string]$ReviewRoot = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Shared-Rooms.Common.ps1')
$project = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
if ($OutputName -notmatch '^[a-zA-Z0-9_.-]+$' -or $OutputName -in @('.','..')) { throw 'Use a simple release folder name.' }
if (!$Engine) { $Engine = $env:GODOT_BIN }
if (!$Engine) { $Engine = 'C:/Users/chees/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe' }
if (!(Test-Path -LiteralPath $Engine -PathType Leaf)) { throw 'Pass -Engine with a Godot 4.7.2 executable.' }
$Engine = (Resolve-Path -LiteralPath $Engine).Path
if (!$ReviewRoot) { $ReviewRoot = Join-Path $project 'build/shared-rooms-review' }
$review = [IO.Path]::GetFullPath((Join-Path $ReviewRoot $OutputName))
$release = Join-Path $project ('build/'+$OutputName)
$archive = $release+'.zip'
foreach ($path in @($release,$archive,$review)) {
    if (Test-Path -LiteralPath $path) { throw "Output already exists; choose a new OutputName to preserve it: $path" }
}
if (!(Test-Path -LiteralPath (Join-Path $project 'shared_room.tscn'))) { throw 'Shared room scene is missing.' }
$sourceHashes = @(Get-ChildItem -LiteralPath $project -File | Where-Object {
    $_.Extension -in @('.gd','.tscn','.tres') -or $_.Name -in @('project.godot','export_presets.cfg')
} | ForEach-Object { [pscustomobject]@{path=$_.Name;sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash} })
New-Item -ItemType Directory -Path $release,$review -Force | Out-Null
$pack = Join-Path $release 'Blackward.pck'
$oldAppData = $env:APPDATA
$oldLocalAppData = $env:LOCALAPPDATA
try {
    $env:APPDATA = Join-Path $review 'runtime/AppData/Roaming'
    $env:LOCALAPPDATA = Join-Path $review 'runtime/AppData/Local'
    New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA -Force | Out-Null
    foreach ($phase in @('import','export')) {
        $arguments = @('--headless','--path',(Quote-SharedRoomArgument $project),'--editor')
        if ($phase -eq 'import') { $arguments += @('--import','--quit') }
        else { $arguments += @('--export-pack','"Windows Desktop"',(Quote-SharedRoomArgument $pack)) }
        $stdout = Join-Path $review ($phase+'.log')
        $stderr = Join-Path $review ($phase+'.err')
        $process = Start-Process -FilePath $Engine -ArgumentList $arguments -WindowStyle Hidden -PassThru -Wait -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        $log = [IO.File]::ReadAllText($stdout)+[IO.File]::ReadAllText($stderr)
        if ($process.ExitCode -ne 0 -or $log -match '(?im)(SCRIPT ERROR:|^\s*ERROR:|Parse Error:)') {
            throw "Godot $phase failed. Inspect $stdout and $stderr."
        }
        Write-Output "Godot $phase passed. Logs: $review"
    }
} finally {
    $env:APPDATA = $oldAppData
    $env:LOCALAPPDATA = $oldLocalAppData
}
if (!(Test-Path -LiteralPath $pack -PathType Leaf) -or (Get-Item -LiteralPath $pack).Length -eq 0) { throw 'Game pack export is missing or empty.' }
foreach ($source in $sourceHashes) {
    if ((Get-FileHash -LiteralPath (Join-Path $project $source.path) -Algorithm SHA256).Hash -ne $source.sha256) {
        throw "Source changed during export: $($source.path). Build again after the source is stable."
    }
}
Copy-Item -LiteralPath $Engine -Destination (Join-Path $release 'Godot.exe')
foreach ($name in @('CREDITS.txt','GODOT-LICENSE.txt','GODOT-COPYRIGHT.txt')) {
    Copy-Item -LiteralPath (Join-Path $project $name) -Destination $release
}
foreach ($name in @('cormorantgaramond-OFL.txt','inter-OFL.txt','oswald-OFL.txt')) {
    Copy-Item -LiteralPath (Join-Path $project ('assets/ui/fonts/'+$name)) -Destination $release
}
$releaseTools = Join-Path $release 'tools'
New-Item -ItemType Directory -Path $releaseTools | Out-Null
foreach ($name in @('Shared-Rooms.Common.ps1','Shared-Rooms.Supervisor.ps1','Start-SharedRooms.ps1','Get-SharedRoomsStatus.ps1','Stop-SharedRooms.ps1')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $releaseTools
}
Copy-Item -LiteralPath (Join-Path $project 'docs/SHARED-ROOMS.md') -Destination $release
Copy-Item -LiteralPath (Join-Path $project 'docs/NIGHT-FIELD-COOP.md') -Destination $release
@'
@echo off
setlocal
cd /d "%~dp0"
"%~dp0Godot.exe" --main-pack "%~dp0Blackward.pck"
'@ | Set-Content -LiteralPath (Join-Path $release 'Play.cmd') -Encoding ascii
foreach ($action in @('Start','Stop')) {
    @"
@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\$action-SharedRooms.ps1"
pause
"@ | Set-Content -LiteralPath (Join-Path $release ($action+'-Rooms.cmd')) -Encoding ascii
}
@'
BLACKWARD / SHARED ROOMS WINDOWS PLAYTEST

Extract the whole ZIP and open Play.cmd. Choose Multiplayer, choose The Field
or The Wards, then join. Each shared room has three human slots; no player
needs to host. The server PC and its tunnel must be running to join.

Start-Rooms.cmd and Stop-Rooms.cmd are for the server operator only.
Friends only need Play.cmd. See SHARED-ROOMS.md for service setup and logs.
For a player-hosted Field session, use Host the Field and Join Field Host.
See NIGHT-FIELD-COOP.md for the host address and connection details.
Old releases are kept separately. Credits and licenses are included.
'@ | Set-Content -LiteralPath (Join-Path $release 'PLAYTEST.txt') -Encoding ascii
$manifest = @(Get-ChildItem -LiteralPath $release -Recurse -File | ForEach-Object {
    [pscustomobject]@{path=$_.FullName.Substring($release.Length+1).Replace('\','/');bytes=$_.Length;sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash}
})
Compress-Archive -Path (Join-Path $release '*') -DestinationPath $archive -CompressionLevel Optimal
Write-SharedRoomJson (Join-Path $review 'release.json') ([pscustomobject]@{
    created=(Get-Date).ToUniversalTime().ToString('o');project=$project;engine=$Engine;release=$release;archive=$archive
    archive_sha256=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash;files=$manifest;sources=$sourceHashes
})
Write-Output "Shared rooms Windows playtest ready: $archive"
