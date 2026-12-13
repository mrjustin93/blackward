[CmdletBinding()]
param(
    [string]$Engine = 'C:\Users\chees\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe',
    [string]$Templates = (Join-Path $env:APPDATA 'Godot\export_templates\4.7.2.stable'),
    [string]$ReviewRoot = ''
)

# Export only. Publishing and starting a web server are separate steps.
$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
if ([string]::IsNullOrWhiteSpace($ReviewRoot)) {
    $ReviewRoot = Join-Path $projectRoot 'build\mobile-review'
}
$reviewRoot = [IO.Path]::GetFullPath($ReviewRoot)
$runtimeRoot = Join-Path $reviewRoot 'runtime'
$outputRoot = Join-Path $projectRoot 'build\mobile'
$runtimeRoaming = Join-Path $runtimeRoot 'AppData\Roaming'
$runtimeLocal = Join-Path $runtimeRoot 'AppData\Local'
$runtimeTemplates = Join-Path $runtimeRoaming 'Godot\export_templates\4.7.2.stable'

if (!(Test-Path -LiteralPath $Engine -PathType Leaf)) { throw "Godot executable not found: $Engine" }
$Engine = (Resolve-Path -LiteralPath $Engine).Path
foreach ($folder in @($reviewRoot,$runtimeRoaming,$runtimeLocal,$runtimeTemplates,$outputRoot)) {
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
}
$templateNames = @('web_nothreads_debug.zip','web_nothreads_release.zip')
foreach ($templateName in $templateNames) {
    $runtimeTemplate = Join-Path $runtimeTemplates $templateName
    if (!(Test-Path -LiteralPath $runtimeTemplate -PathType Leaf)) {
        $sourceTemplate = Join-Path $Templates $templateName
        if (!(Test-Path -LiteralPath $sourceTemplate -PathType Leaf)) {
            throw "Godot 4.7.2 single-threaded web template is missing: $sourceTemplate"
        }
        Copy-Item -LiteralPath $sourceTemplate -Destination $runtimeTemplate
    }
}

function Invoke-MobileGodot {
    param([string]$Step,[string[]]$GodotArguments)
    $stdout = Join-Path $reviewRoot ($Step+'.log')
    $stderr = Join-Path $reviewRoot ($Step+'-errors.log')
    $process = Start-Process -FilePath $Engine -ArgumentList $GodotArguments -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $outText = [IO.File]::ReadAllText($stdout)
    $errText = [IO.File]::ReadAllText($stderr)
    # Godot can return exit code zero despite a GDScript/import error.
    if ($process.ExitCode -ne 0 -or ($outText+"`n"+$errText) -match '(?im)^\s*(?:SCRIPT |USER )?ERROR:|\bParse Error:|\bFailed to export project\b') {
        if ($outText.Length -gt 0) { Write-Output $outText }
        if ($errText.Length -gt 0) { Write-Output $errText }
        throw "Mobile $Step failed (exit $($process.ExitCode)). See $stdout and $stderr."
    }
    Write-Output "Mobile $Step passed. Log: $stdout"
    if (![string]::IsNullOrWhiteSpace($errText)) { Write-Output $errText.TrimEnd() }
}

$oldAppData = [Environment]::GetEnvironmentVariable('APPDATA','Process')
$oldLocalAppData = [Environment]::GetEnvironmentVariable('LOCALAPPDATA','Process')
try {
    # Keep editor settings, user data, shader caches and export templates inside
    # the selected review folder instead of the user's normal AppData.
    [Environment]::SetEnvironmentVariable('APPDATA',$runtimeRoaming,'Process')
    [Environment]::SetEnvironmentVariable('LOCALAPPDATA',$runtimeLocal,'Process')
    Invoke-MobileGodot -Step 'mobile-import' -GodotArguments @('--headless','--editor','--path',('"'+$projectRoot+'"'),'--import','--quit')
    $entry = Join-Path $outputRoot 'index.html'
    Invoke-MobileGodot -Step 'mobile-export' -GodotArguments @('--headless','--editor','--path',('"'+$projectRoot+'"'),'--export-release','Web',('"'+$entry+'"'))
} finally {
    [Environment]::SetEnvironmentVariable('APPDATA',$oldAppData,'Process')
    [Environment]::SetEnvironmentVariable('LOCALAPPDATA',$oldLocalAppData,'Process')
}

$files = @('index.html','index.js','index.wasm','index.pck')
foreach ($name in $files) {
    $path = Join-Path $outputRoot $name
    if (!(Test-Path -LiteralPath $path -PathType Leaf) -or (Get-Item -LiteralPath $path).Length -eq 0) {
        throw "Export did not produce a complete web game: $name is missing or empty."
    }
}

# A server can deliver these without recompressing each phone download.
foreach ($name in @('index.wasm','index.pck')) {
    $source = Join-Path $outputRoot $name
    $destination = $source+'.gz'
    $inputStream = [IO.File]::OpenRead($source)
    try {
        $outputStream = [IO.File]::Create($destination)
        try {
            $gzip = [IO.Compression.GZipStream]::new($outputStream,[IO.Compression.CompressionLevel]::Optimal,$true)
            try { $inputStream.CopyTo($gzip) } finally { $gzip.Dispose() }
        } finally { $outputStream.Dispose() }
    } finally { $inputStream.Dispose() }
    $files += $name+'.gz'
}

$manifest = foreach ($name in $files) {
    $path = Join-Path $outputRoot $name
    [pscustomobject]@{name=$name;bytes=(Get-Item -LiteralPath $path).Length;sha256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()}
}
[pscustomobject]@{
    built_at=(Get-Date).ToUniversalTime().ToString('o')
    engine=$Engine
    templates=@($templateNames | ForEach-Object { '4.7.2.stable/'+$_ })
    preset='Web'
    output=$outputRoot
    files=@($manifest)
} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $reviewRoot 'mobile-build.json') -Encoding utf8

Write-Output "Mobile web export ready: $outputRoot"
Write-Output 'Local preview: python tools/serve-mobile.py'
