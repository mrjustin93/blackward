[CmdletBinding()]
param(
    [switch]$Preview,
    [string]$ConfigPath = (Join-Path $env:USERPROFILE '.cloudflared\config.yml'),
    [ValidateRange(1,65535)][int]$TeamPort = 18779
)
$ErrorActionPreference = 'Stop'
$cloud = Get-Command cloudflared -CommandType Application -ErrorAction SilentlyContinue
if ($cloud) {
    $exe = $cloud.Source
} else {
    $exe = @("${env:ProgramFiles(x86)}\cloudflared\cloudflared.exe", "$env:ProgramFiles\cloudflared\cloudflared.exe") |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
if (!$exe) { throw 'cloudflared.exe was not found.' }
$path = (Resolve-Path -LiteralPath $ConfigPath).Path
$old = [IO.File]::ReadAllText($path)
$site = 'blackward.saganweb.com'
$base = [regex]::Matches($old,'(?m)^([ \t]*)-[ \t]*hostname:[ \t]*blackward\.saganweb\.com[ \t]*\r?\n[ \t]*service:[ \t]*http://127\.0\.0\.1:8776[ \t]*\r?$')
if ($base.Count -ne 1) { throw 'Expected exactly one Blackward web route on port 8776.' }
$indent = $base[0].Groups[1].Value
$nl = if ($old.Contains("`r`n")) {"`r`n"} else {"`n"}
$blockPattern = '(?ms)^'+[regex]::Escape($indent)+'-[ \t]*hostname:[ \t]*blackward\.saganweb\.com[ \t]*\r?\n.*?(?=^'+[regex]::Escape($indent)+'-[ \t]|\z)'
$teamRoutes = @()
foreach ($block in [regex]::Matches($old,$blockPattern)) {
    $routePath = [regex]::Match($block.Value,'(?m)^[ \t]+path:[ \t]*([^\r\n#]+)')
    if (!$routePath.Success) { continue }
    $routeValue = $routePath.Groups[1].Value.Trim().Trim('"').Trim("'")
    if ($routeValue -eq '^/team/?$') { $teamRoutes += $block }
    elseif ($routeValue -match '/team(?:[/?$]|$)') { throw 'An existing /team route uses a different path expression. Review it before updating.' }
}
if ($teamRoutes.Count -gt 1) { throw 'Duplicate /team routes already exist. Keep one route before updating.' }
$updated = $old
if ($teamRoutes.Count -eq 1) {
    $route = $teamRoutes[0]
    $service = [regex]::Matches($route.Value,'(?m)^[ \t]+service:[ \t]*http://127\.0\.0\.1:(?<port>[0-9]+)[ \t]*(?:#[^\r\n]*)?\r?$')
    if ($service.Count -ne 1) { throw 'The existing /team route does not have one loopback HTTP origin. Review it before updating.' }
    $port = $service[0].Groups['port']
    $updated = $old.Remove($route.Index+$port.Index,$port.Length).Insert($route.Index+$port.Index,[string]$TeamPort)
} else {
    $entry = "$indent- hostname: $site$nl$indent  path: ^/team/?`$$nl$indent  service: http://127.0.0.1:$TeamPort$nl"
    $updated = $old.Insert($base[0].Index,$entry)
}
$dir = if ($Preview) { [IO.Path]::GetTempPath() } else { Split-Path -Parent $path }
$candidate = Join-Path $dir ('blackward-team-' + [guid]::NewGuid() + '.yml')
function Get-TeamRouteService {
    param([string]$File,[string]$Url)
    $result = & $exe tunnel --config $File ingress rule $Url 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "Unable to validate route: $Url" }
    $match = [regex]::Match($result,'(?m)^\s*service:\s*(\S+)')
    if (!$match.Success) { throw "No service returned for route: $Url" }
    return $match.Groups[1].Value
}
try {
    [IO.File]::WriteAllText($candidate,$updated,[Text.UTF8Encoding]::new($false))
    & $exe tunnel --config $candidate ingress validate
    if ($LASTEXITCODE -ne 0) { throw 'Tunnel validation failed.' }
    foreach ($suffix in @('/team','/team/')) {
        if ((Get-TeamRouteService $candidate ("https://$site"+$suffix)) -ne "http://127.0.0.1:$TeamPort") {
            throw "Unexpected routing for $suffix. An earlier rule may shadow the team route."
        }
    }
    # These checks evaluate local config only; they do not contact the sites.
    $preservedUrls = @("https://$site/","https://$site/mobile/","https://$site/rooms/field","https://$site/rooms/wards","https://$site/team/extra")
    foreach ($hostMatch in [regex]::Matches($old,'(?m)^\s*-\s*hostname:\s*([a-zA-Z0-9.-]+)\s*\r?$')) {
        $preservedUrls += 'https://'+$hostMatch.Groups[1].Value+'/'
    }
    foreach ($url in @($preservedUrls | Select-Object -Unique)) {
        if ((Get-TeamRouteService $path $url) -ne (Get-TeamRouteService $candidate $url)) {
            throw "An unrelated route changed: $url"
        }
    }
    Write-Host "Verified /team routes to port $TeamPort; existing web, room and other-hostname routes are preserved."
    if ($Preview -or $updated -ceq $old) { return }
    if ([IO.File]::ReadAllText($path) -cne $old) { throw 'Tunnel configuration changed during validation. Run again.' }
    $backup = "$path.blackward-team-$(Get-Date -Format yyyyMMdd-HHmmssfff).bak"
    [IO.File]::Replace($candidate,$path,$backup)
    Write-Host "Backup: $backup"
    Write-Host 'Reload the shared tunnel when convenient. Team address: wss://blackward.saganweb.com/team'
} finally {
    if (Test-Path -LiteralPath $candidate) { Remove-Item -LiteralPath $candidate }
}
