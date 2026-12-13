[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path $env:USERPROFILE '.cloudflared/config.yml'),
    [string]$Cloudflared = '',
    [string]$ReviewRoot = '',
    [int]$FieldPort = 18777,
    [int]$WardsPort = 18778
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Shared-Rooms.Common.ps1')
$project = Split-Path -Parent $PSScriptRoot
if ($FieldPort -lt 1 -or $FieldPort -gt 65535 -or $WardsPort -lt 1 -or $WardsPort -gt 65535 -or $FieldPort -eq $WardsPort) { throw 'Choose two distinct valid TCP ports.' }
if (!$ReviewRoot) { $ReviewRoot = Join-Path $project 'build/shared-room-routing' }
$review = [IO.Path]::GetFullPath((Join-Path $ReviewRoot ((Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N'))))
$config = (Resolve-Path -LiteralPath $ConfigPath).Path
if (!$Cloudflared) {
    $command = Get-Command cloudflared -CommandType Application -ErrorAction SilentlyContinue
    if ($command) { $Cloudflared = $command.Source }
    else { $Cloudflared = 'G:/cod/programs/codex/tools/cloudflared.exe' }
}
if (!(Test-Path -LiteralPath $Cloudflared -PathType Leaf)) { throw 'Pass -Cloudflared with the cloudflared executable path.' }
$old = [IO.File]::ReadAllText($config)
$originalHash = (Get-FileHash -LiteralPath $config -Algorithm SHA256).Hash
$base = [regex]::Matches($old,'(?m)^([ \t]*)-[ \t]*hostname:[ \t]*blackward\.saganweb\.com[ \t]*\r?\n[ \t]*service:[ \t]*http://127\.0\.0\.1:8776[ \t]*\r?$')
if ($base.Count -ne 1) { throw 'Expected exactly one broad Blackward web route on port 8776.' }
$indent = $base[0].Groups[1].Value
$nl = if ($old.Contains("`r`n")) { "`r`n" } else { "`n" }
$entries = ''
foreach ($room in @(@('field',$FieldPort),@('wards',$WardsPort))) {
    $entries += $indent+'- hostname: blackward.saganweb.com'+$nl+$indent+'  path: ^/rooms/'+$room[0]+'/?$'+$nl+$indent+'  service: http://127.0.0.1:'+$room[1]+$nl
}
$updated = $old
$added = !$old.Contains($entries)
if ($added) {
    if ($old -match '(?m)^\s*path:.*\/rooms\/(field|wards)') { throw 'Room routes already exist in a different form; review them manually.' }
    $updated = $old.Insert($base[0].Index,$entries)
}
New-Item -ItemType Directory -Path $review -Force | Out-Null
$candidate = Join-Path $review 'config.candidate.yml'
[IO.File]::WriteAllText($candidate,$updated,[Text.UTF8Encoding]::new($false))
$validation = & $Cloudflared tunnel --config $candidate ingress validate 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { throw "Candidate failed cloudflared ingress validation: $validation" }
[IO.File]::WriteAllText((Join-Path $review 'validation.log'),$validation)
function Get-RouteService {
    param([string]$File,[string]$Url)
    $result = & $Cloudflared tunnel --config $File ingress rule $Url 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "Unable to validate route: $Url" }
    $match = [regex]::Match($result,'(?m)^\s*service:\s*(\S+)')
    if (!$match.Success) { throw "No service returned for route: $Url" }
    return $match.Groups[1].Value
}
$checks = @()
foreach ($probe in @(@('/rooms/field',$FieldPort),@('/rooms/field/',$FieldPort),@('/rooms/wards',$WardsPort),@('/rooms/wards/',$WardsPort),@('/',8776),@('/mobile/',8776),@('/rooms/field/extra',8776),@('/rooms/wards/extra',8776))) {
    $url = 'https://blackward.saganweb.com'+$probe[0]
    $service = Get-RouteService $candidate $url
    if ($service -ne ('http://127.0.0.1:'+$probe[1])) { throw "Unexpected candidate service for $url" }
    $checks += [pscustomobject]@{url=$url;service=$service}
}
# These are local routing evaluations. They make no requests to the public sites.
$preservedUrls = @('https://blackward.saganweb.com/team','https://blackward.saganweb.com/team/')
foreach ($match in [regex]::Matches($old,'(?m)^\s*-\s*hostname:\s*([a-zA-Z0-9.-]+)\s*\r?$')) {
    $preservedUrls += 'https://'+$match.Groups[1].Value+'/'
}
foreach ($url in @($preservedUrls | Select-Object -Unique)) {
    $before = Get-RouteService $config $url
    $after = Get-RouteService $candidate $url
    if ($before -ne $after) { throw "An existing route changed: $url" }
    $checks += [pscustomobject]@{url=$url;service=$after;unchanged=$true}
}
if ((Get-FileHash -LiteralPath $config -Algorithm SHA256).Hash -ne $originalHash) { throw 'Live config changed during preparation; prepare another candidate.' }
$diff = if ($added) { 'Added immediately before the existing Blackward web route:'+$nl+ (($entries.TrimEnd() -split '\r?\n' | ForEach-Object {'+ '+$_}) -join $nl) } else { 'No change: both exact shared-room routes already exist.' }
[IO.File]::WriteAllText((Join-Path $review 'routes.diff.txt'),$diff,[Text.UTF8Encoding]::new($false))
Write-SharedRoomJson (Join-Path $review 'routes.json') ([pscustomobject]@{
    created=(Get-Date).ToUniversalTime().ToString('o');source=$config;source_sha256=$originalHash;candidate=$candidate
    candidate_sha256=(Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash;changed=$added;checks=$checks
})
Write-Output $diff
Write-Output "Validated candidate: $candidate"
Write-Output 'Live config and all processes are unchanged. Review the diff before applying and reloading the shared tunnel.'
