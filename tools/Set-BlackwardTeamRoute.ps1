[CmdletBinding()]
param(
    [switch]$Preview,
    [string]$ConfigPath = (Join-Path $env:USERPROFILE '.cloudflared\config.yml')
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
$base = [regex]::Match($old,'(?m)^([ \t]*)-[ \t]*hostname:[ \t]*blackward\.saganweb\.com[ \t]*\r?\n[ \t]*service:[ \t]*http://127\.0\.0\.1:8776[ \t]*\r?$')
if (!$base.Success) { throw 'The expected Blackward web route on port 8776 was not found.' }
$indent = $base.Groups[1].Value
$nl = if ($old.Contains("`r`n")) {"`r`n"} else {"`n"}
$entry = "$indent- hostname: $site$nl$indent  path: ^/team/?`$$nl$indent  service: http://127.0.0.1:8777$nl"
$updated = $old
if (!$old.Contains($entry)) { $updated = $old.Insert($base.Index,$entry) }
$dir = if ($Preview) { [IO.Path]::GetTempPath() } else { Split-Path -Parent $path }
$candidate = Join-Path $dir ('blackward-team-' + [guid]::NewGuid() + '.yml')
try {
    [IO.File]::WriteAllText($candidate,$updated)
    & $exe tunnel --config $candidate ingress validate
    if ($LASTEXITCODE -ne 0) { throw 'Tunnel validation failed.' }
    foreach ($probe in @(@('/team','8777'),@('/','8776'))) {
        $result = & $exe tunnel --config $candidate ingress rule ("https://$site" + $probe[0]) 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0 -or $result -notmatch ('http://127\.0\.0\.1:' + $probe[1] + '\b')) {
            throw "Unexpected routing for $($probe[0])."
        }
    }
    Write-Host 'Verified /team routes to port 8777 and / routes to the existing site on port 8776.'
    if ($Preview -or $updated -ceq $old) { return }
    if ([IO.File]::ReadAllText($path) -cne $old) { throw 'Tunnel configuration changed during validation. Run again.' }
    $backup = "$path.blackward-team-$(Get-Date -Format yyyyMMdd-HHmmssfff).bak"
    [IO.File]::Replace($candidate,$path,$backup)
    Write-Host "Backup: $backup"
    Write-Host 'Reload the shared tunnel when convenient. Team address: wss://blackward.saganweb.com/team'
} finally {
    if (Test-Path -LiteralPath $candidate) { Remove-Item -LiteralPath $candidate }
}
