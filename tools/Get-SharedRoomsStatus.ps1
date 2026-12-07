[CmdletBinding()]
param([string]$RuntimeRoot='', [switch]$Json)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Shared-Rooms.Common.ps1')
$runtime = Get-SharedRoomRuntime (Split-Path -Parent $PSScriptRoot) $RuntimeRoot
$state = Read-SharedRoomState $runtime
if ($null -eq $state) { Write-Output 'Shared rooms have not been started from this runtime folder.'; return }
$alive = Test-SharedRoomSupervisor $state
if ($Json) {
    [pscustomobject]@{supervisor_verified=$alive;state=$state} | ConvertTo-Json -Depth 9
    return
}
Write-Output ("Supervisor: "+$(if ($alive -or $state.status -in @('stopped','failed')) { $state.status } else { 'not running (saved state may be stale)' }))
$state.rooms | Select-Object map,port,pid,listening,restarts,message | Format-Table -AutoSize
Write-Output "Logs: $($state.session)"
if ($state.failure) { Write-Output "Last failure: $($state.failure)" }
