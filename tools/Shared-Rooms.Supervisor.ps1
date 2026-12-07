[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$ConfigPath)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Shared-Rooms.Common.ps1')
$config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
$statePath = Join-Path $config.runtime 'state.json'
$lockPath = Join-Path $config.runtime 'supervisor.lock'
$lock = $null
$rooms = @{}
$manager = Get-Process -Id $PID
$status = 'starting'
$failure = ''
$stopping = $false

function Save-State {
    $roomStates = foreach ($name in @('field','wards')) {
        $room = $rooms[$name]
        if ($null -eq $room) { continue }
        $alive = $null -ne $room.process -and !$room.process.HasExited
        [pscustomobject]@{
            map=$name;port=$room.port;pid=$(if ($alive) { $room.process.Id } else { $null })
            started=$room.started;listening=($alive -and $room.ready -and (Test-SharedRoomPort $room.port))
            restarts=$room.restarts;last_exit=$room.last_exit;next_restart=$room.next.ToString('o')
            stdout=$room.stdout;stderr=$room.stderr;stop_file=$room.stop_file;message=$room.message
        }
    }
    Write-SharedRoomJson $statePath ([pscustomobject]@{
        instance=$config.instance;status=$status;updated=(Get-Date).ToUniversalTime().ToString('o')
        supervisor_pid=$(if ($stopping) { $null } else { $PID });supervisor_started=$manager.StartTime.ToUniversalTime().ToString('o')
        supervisor_script=$PSCommandPath;config_path=$ConfigPath;engine=$config.engine;project=$config.project
        stop_request=$config.stop_request;session=$config.session;failure=$failure;rooms=@($roomStates)
    })
}

function Start-Room {
    param([hashtable]$Room)
    if (Test-SharedRoomPort $Room.port) {
        $Room.message = 'Port is occupied by another listener; no process was stopped.'
        $Room.next = [DateTime]::UtcNow.AddSeconds(30)
        return
    }
    $Room.attempt += 1
    $label = '{0}-{1:0000}' -f $Room.name,$Room.attempt
    $Room.stdout = Join-Path $config.session ($label+'.log')
    $Room.stderr = Join-Path $config.session ($label+'.err')
    $Room.stop_file = Join-Path $config.session ($label+'.stop')
    $Room.ready = $false
    $arguments = @('--headless')
    if ($config.pack) { $arguments += @('--main-pack',(Quote-SharedRoomArgument $config.pack)) }
    else { $arguments += @('--path',(Quote-SharedRoomArgument $config.project)) }
    $arguments += @('res://shared_room.tscn','--',('--shared-room='+$Room.name),('--room-port='+$Room.port),
        (Quote-SharedRoomArgument ('--room-stop-file='+$Room.stop_file)))
    $Room.process = Start-Process -FilePath $config.engine -ArgumentList $arguments -WorkingDirectory $config.project -WindowStyle Hidden -PassThru -RedirectStandardOutput $Room.stdout -RedirectStandardError $Room.stderr
    # Retain the actual process handle, rather than later targeting an arbitrary PID.
    $null = $Room.process.Handle
    $Room.started = $Room.process.StartTime.ToUniversalTime().ToString('o')
    $Room.launched = [DateTime]::UtcNow
    $Room.message = 'Starting room'
}

try {
    # The exclusive file handle prevents duplicate managers even during a start race.
    $lock = [IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    foreach ($name in @('field','wards')) {
        $port = [int]$config.ports.$name
        if (Test-SharedRoomPort $port) { throw "Port $port is already listening; leave that service alone." }
        $rooms[$name] = @{name=$name;port=$port;process=$null;attempt=0;restarts=0;last_exit=$null;started=$null;
            launched=[DateTime]::UtcNow;next=[DateTime]::UtcNow;stdout='';stderr='';stop_file='';message='Waiting';backoff=1;ready=$false}
    }
    Save-State
    while ($true) {
        if (Test-Path -LiteralPath $config.stop_request -PathType Leaf) {
            if ([IO.File]::ReadAllText($config.stop_request).Trim() -eq $config.instance) { break }
        }
        foreach ($name in @('field','wards')) {
            $room = $rooms[$name]
            if ($null -ne $room.process -and $room.process.HasExited) {
                $room.last_exit = $room.process.ExitCode
                $room.process.Dispose()
                $room.process = $null
                $room.restarts += 1
                $room.next = [DateTime]::UtcNow.AddSeconds($room.backoff)
                $room.message = 'Exited; restarting after backoff'
                $room.backoff = [Math]::Min(30,$room.backoff*2)
            }
            if ($null -eq $room.process -and [DateTime]::UtcNow -ge $room.next) {
                try { Start-Room $room } catch {
                    $room.message = 'Launch failed: '+$_.Exception.Message
                    $room.next = [DateTime]::UtcNow.AddSeconds($room.backoff)
                    $room.backoff = [Math]::Min(30,$room.backoff*2)
                    Write-Warning $room.message
                }
            }
            if ($null -ne $room.process -and !$room.process.HasExited) {
                if (([DateTime]::UtcNow-$room.launched).TotalSeconds -gt 60) { $room.backoff = 1 }
                if (!$room.ready -and (Test-Path -LiteralPath $room.stdout -PathType Leaf)) {
                    $room.ready = $null -ne (Select-String -LiteralPath $room.stdout -SimpleMatch ('ROOM READY map='+$name+' port='+$room.port+' capacity=3') | Select-Object -First 1)
                }
                if ($room.ready -and (Test-SharedRoomPort $room.port)) { $room.message = 'Listening' }
            }
        }
        $ready = @($rooms.Values | Where-Object { $null -ne $_.process -and !$_.process.HasExited -and $_.ready -and (Test-SharedRoomPort $_.port) }).Count
        $status = if ($ready -eq 2) { 'running' } else { 'starting-or-recovering' }
        Save-State
        Start-Sleep -Milliseconds 500
    }
} catch {
    $failure = $_.Exception.Message
    Write-Error -Message $failure -ErrorAction Continue
} finally {
    # Only the manager holding the lock owns these children or the shared state.
    if ($null -ne $lock) {
        $status = 'stopping'
        try { Save-State } catch { Write-Warning $_.Exception.Message }
        foreach ($room in $rooms.Values) {
            if ($null -ne $room.process -and !$room.process.HasExited -and $room.stop_file) {
                [IO.File]::WriteAllText($room.stop_file,'stop')
            }
        }
        $deadline = [DateTime]::UtcNow.AddSeconds(12)
        while ([DateTime]::UtcNow -lt $deadline -and @($rooms.Values | Where-Object { $null -ne $_.process -and !$_.process.HasExited }).Count -gt 0) {
            Start-Sleep -Milliseconds 100
        }
        foreach ($room in $rooms.Values) {
            if ($null -ne $room.process) {
                if (!$room.process.HasExited) {
                    Write-Warning "Room $($room.name) did not exit gracefully; stopping its held child process handle."
                    $room.process.Kill()
                    $null = $room.process.WaitForExit(3000)
                }
                if ($room.process.HasExited) { $room.last_exit = $room.process.ExitCode }
                $room.process.Dispose()
                $room.process = $null
                $room.message = 'Stopped'
            }
        }
        $status = if ($failure) { 'failed' } else { 'stopped' }
        $stopping = $true
        try { Save-State } catch { Write-Warning $_.Exception.Message }
        $lock.Dispose()
    }
}
if ($failure) { exit 1 }
