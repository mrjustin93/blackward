Set-StrictMode -Version 2

function Write-SharedRoomJson {
    param([string]$Path,$Value)
    $temporary = $Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    [IO.File]::WriteAllText($temporary,($Value | ConvertTo-Json -Depth 9),[Text.UTF8Encoding]::new($false))
    $deadline = [DateTime]::UtcNow.AddSeconds(2)
    while ($true) {
        try {
            if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($temporary,$Path,[NullString]::Value) }
            else { [IO.File]::Move($temporary,$Path) }
            break
        } catch [IO.IOException] {
            # Windows indexers and older readers may briefly hold a file without
            # delete sharing. Keep the last complete state until replacement wins.
            if ([DateTime]::UtcNow -ge $deadline) { throw }
            Start-Sleep -Milliseconds 25
        }
    }
}

function Read-SharedRoomState {
    param([string]$RuntimeRoot)
    $path = Join-Path $RuntimeRoot 'state.json'
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    # Allow atomic replacement while this reader still owns the previous file.
    $stream = [IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    $reader = $null
    try {
        $reader = [IO.StreamReader]::new($stream,[Text.Encoding]::UTF8)
        return $reader.ReadToEnd() | ConvertFrom-Json
    } finally {
        if ($null -ne $reader) { $reader.Dispose() } else { $stream.Dispose() }
    }
}

function Test-SharedRoomSupervisor {
    param($State)
    if ($null -eq $State -or !$State.supervisor_pid) { return $false }
    $process = Get-Process -Id ([int]$State.supervisor_pid) -ErrorAction SilentlyContinue
    if ($null -eq $process) { return $false }
    # PowerShell 7 decodes ISO JSON timestamps as DateTime; Windows PowerShell 5
    # leaves them as strings. Normalize both before comparing process identity.
    if ($process.StartTime.ToUniversalTime().Ticks -ne ([DateTime]$State.supervisor_started).ToUniversalTime().Ticks) { return $false }
    $details = Get-CimInstance Win32_Process -Filter ('ProcessId = '+[int]$State.supervisor_pid) -ErrorAction Stop
    if ($null -eq $details -or !$details.CommandLine) { return $false }
    return $details.CommandLine.IndexOf([string]$State.supervisor_script,[StringComparison]::OrdinalIgnoreCase) -ge 0 -and
        $details.CommandLine.IndexOf([string]$State.config_path,[StringComparison]::OrdinalIgnoreCase) -ge 0
}

function Test-SharedRoomPort {
    param([int]$Port)
    return @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() |
        Where-Object { $_.Port -eq $Port }).Count -gt 0
}

function Get-SharedRoomRuntime {
    param([string]$Project,[string]$Requested)
    if ([string]::IsNullOrWhiteSpace($Requested)) { return [IO.Path]::GetFullPath((Join-Path $Project 'build/shared-rooms')) }
    return [IO.Path]::GetFullPath($Requested)
}

function Quote-SharedRoomArgument {
    param([string]$Value)
    if ($Value.Contains('"')) { throw 'Arguments containing literal quotes are not supported.' }
    return '"'+$Value+'"'
}
