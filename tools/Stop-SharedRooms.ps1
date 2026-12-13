[CmdletBinding()]
param([string]$RuntimeRoot='')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Shared-Rooms.Common.ps1')
$runtime = Get-SharedRoomRuntime (Split-Path -Parent $PSScriptRoot) $RuntimeRoot
$state = Read-SharedRoomState $runtime
if ($null -eq $state) { Write-Output 'No managed shared room session was found.'; return }
if (!(Test-SharedRoomSupervisor $state)) {
    if ($state.status -in @('stopped','failed')) { Write-Output 'Shared room supervisor is already stopped.'; return }
    throw 'The saved supervisor identity is no longer running. No PID was stopped. Inspect room logs/processes before restarting.'
}
$request = [IO.Path]::GetFullPath([string]$state.stop_request)
$session = [IO.Path]::GetFullPath([string]$state.session).TrimEnd([IO.Path]::DirectorySeparatorChar)
if (!$request.StartsWith($session+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or
    !$session.StartsWith([IO.Path]::GetFullPath($runtime).TrimEnd([IO.Path]::DirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Stop request path is outside the managed runtime.'
}
[IO.File]::WriteAllText($request,[string]$state.instance)
$deadline = [DateTime]::UtcNow.AddSeconds(20)
while ([DateTime]::UtcNow -lt $deadline) {
    $latest = Read-SharedRoomState $runtime
    if ($null -ne $latest -and $latest.instance -eq $state.instance -and $latest.status -in @('stopped','failed')) {
        Write-Output 'Shared rooms stopped. Other Godot games and the tunnel were left running.'
        return
    }
    Start-Sleep -Milliseconds 250
}
throw 'Shutdown was requested but has not completed. Inspect the supervisor log; no unrelated PID was stopped.'
