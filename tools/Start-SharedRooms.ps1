[CmdletBinding()]
param([string]$Engine='', [string]$RuntimeRoot='', [int]$FieldPort=18777, [int]$WardsPort=18778, [int]$WaitReadySeconds=45)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Shared-Rooms.Common.ps1')
$project = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$runtime = Get-SharedRoomRuntime $project $RuntimeRoot
if ($FieldPort -lt 1 -or $FieldPort -gt 65535 -or $WardsPort -lt 1 -or $WardsPort -gt 65535 -or $FieldPort -eq $WardsPort) { throw 'Choose two distinct valid TCP ports.' }
if ($WaitReadySeconds -lt 1 -or $WaitReadySeconds -gt 60) { throw 'WaitReadySeconds must be between 1 and 60.' }
$oldState = Read-SharedRoomState $runtime
if (Test-SharedRoomSupervisor $oldState) {
    Write-Output "Shared room supervisor is already running (PID $($oldState.supervisor_pid))."
    & (Join-Path $PSScriptRoot 'Get-SharedRoomsStatus.ps1') -RuntimeRoot $runtime
    return
}
foreach ($port in @($FieldPort,$WardsPort)) { if (Test-SharedRoomPort $port) { throw "Port $port is occupied. No existing process was stopped." } }
if (!$Engine) {
    $Engine = Join-Path $project 'Godot.exe'
    if (!(Test-Path -LiteralPath $Engine)) { $Engine = $env:GODOT_BIN }
    if (!$Engine) { $Engine = 'C:/Users/chees/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe' }
}
if (!(Test-Path -LiteralPath $Engine -PathType Leaf)) { throw 'Pass -Engine with a Godot 4.7.2 executable.' }
$Engine = (Resolve-Path -LiteralPath $Engine).Path
$pack = Join-Path $project 'Blackward.pck'
if (!(Test-Path -LiteralPath $pack -PathType Leaf)) {
    $pack = ''
    if (!(Test-Path -LiteralPath (Join-Path $project 'shared_room.tscn'))) { throw 'Shared room scene is missing.' }
}
$instance = [guid]::NewGuid().ToString('N')
$session = Join-Path $runtime ('sessions/'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$instance)
New-Item -ItemType Directory -Path $session -Force | Out-Null
$configPath = Join-Path $session 'config.json'
$supervisor = Join-Path $PSScriptRoot 'Shared-Rooms.Supervisor.ps1'
$powershell = (Get-Process -Id $PID).Path
Write-SharedRoomJson $configPath ([pscustomobject]@{
    instance=$instance;project=$project;engine=$Engine;pack=$pack;runtime=$runtime;session=$session
    stop_request=(Join-Path $session 'supervisor.stop');ports=@{field=$FieldPort;wards=$WardsPort}
})
$arguments = @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Quote-SharedRoomArgument $supervisor),'-ConfigPath',(Quote-SharedRoomArgument $configPath))
$manager = Start-Process -FilePath $powershell -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $session 'supervisor.log') -RedirectStandardError (Join-Path $session 'supervisor.err')
$deadline = [DateTime]::UtcNow.AddSeconds($WaitReadySeconds)
while ([DateTime]::UtcNow -lt $deadline) {
    if ($manager.HasExited) { throw "Supervisor exited. Inspect $session/supervisor.err" }
    $state = Read-SharedRoomState $runtime
    if ($null -ne $state -and $state.instance -eq $instance -and $state.status -eq 'running') {
        Write-Output 'Shared rooms are listening. The PC and existing tunnel must stay running.'
        & (Join-Path $PSScriptRoot 'Get-SharedRoomsStatus.ps1') -RuntimeRoot $runtime
        return
    }
    Start-Sleep -Milliseconds 250
}
throw "Supervisor started but both rooms are not listening yet. It continues retrying; inspect $session and Get-SharedRoomsStatus.ps1."
