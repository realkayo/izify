[CmdletBinding()]
param(
    [string]$SourceRoot,
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'Izify'),
    [switch]$NoPath,
    [switch]$NoAutoStart,
    [switch]$RemoveStoreSpotify,
    [switch]$NoPauseOnError,
    [switch]$Launch
)
try {
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false) } catch {}
$script:IzifyInstallerAnsi = $false
try {
    if (-not ('IzifyInstallConsole' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class IzifyInstallConsole {
    [DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int handle);
    [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr handle, out uint mode);
    [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr handle, uint mode);
}
'@
    }
    $consoleHandle = [IzifyInstallConsole]::GetStdHandle(-11)
    [uint32]$consoleMode = 0
    if ([IzifyInstallConsole]::GetConsoleMode($consoleHandle, [ref]$consoleMode)) {
        $script:IzifyInstallerAnsi = [IzifyInstallConsole]::SetConsoleMode($consoleHandle, ($consoleMode -bor 4))
    }
} catch {}
function Write-IzifyInstall {
    param([string]$Message, [string]$Level = 'INFO', [switch]$Logo)
    $line = if ($Level) { '[' + $Level + '] ' + $Message } else { $Message }
    if ($Logo -and $script:IzifyInstallerAnsi) {
        $escape = [char]27
        Write-Host ("${escape}[38;2;255;168;209m" + $line + "${escape}[0m")
    } elseif ($Logo) { Write-Host $line -ForegroundColor Magenta }
    elseif ($Level -eq 'ERRO') { Write-Host $line -ForegroundColor Red }
    else { Write-Host $line }
}
Write-IzifyInstall 'Preparing install...'
if ($NoAutoStart -and ($Launch -or $RemoveStoreSpotify)) {
    throw '-Launch and -RemoveStoreSpotify require automatic installation. Drop -NoAutoStart.'
}
if (-not $SourceRoot) { $SourceRoot = $PSScriptRoot }
$files = @(
    'VERSION','tools/updates.ps1','src/core/updates.js','src/core/markers.js','src/core/native.js',
    'run.ps1','launch.ps1','uninstall.ps1','build.ps1','izify-ui.js','probe.js',
    'tools/spotify-setup.ps1','tools/auto-start.ps1','tools/launcher.cs','tools/idle.cs','tools/uninstall.ps1',
    'tools/bundle.ps1','tools/cdp.ps1','tools/benchmark.ps1','tools/download-bridge.ps1','tools/download-worker.ps1',
    'src/ui.css','src/panel-extras.js','src/core/logs.js','src/core/storage.js','src/core/assets.js','src/core/performance.js',
    'src/core/plugins.js','src/core/themes.js','src/core/gaara.js','src/core/lyrics.js','src/core/personalization.js','src/core/download-bridge.js',
    'assets/logo.txt','assets/icons/download.svg','assets/icons/LICENSE',
    'assets/themes/kuromi/head.png','assets/themes/kuromi/wallpaper.png','assets/themes/kuromi/liked-songs.png',
    'assets/themes/gaara/head.png','assets/themes/gaara/wallpaper.jpg','assets/themes/gaara/seal.svg','assets/themes/gaara/gourd.svg','assets/themes/gaara/liked-songs.svg',
    'plugins/ad-block.js','plugins/download.js','plugins/example.js'
)
$local = $SourceRoot -and (Test-Path -LiteralPath (Join-Path $SourceRoot 'run.ps1') -PathType Leaf)
$utf8 = New-Object System.Text.UTF8Encoding($false)
$Destination = [System.IO.Path]::GetFullPath($Destination)
$manifest = @{}
function Get-IzifyRemotePackage {
    $ProgressPreference = 'SilentlyContinue'
    $archive = $null
    $stream = $null
    try {
        Add-Type -AssemblyName System.IO.Compression
        $commit = Invoke-RestMethod 'https://api.github.com/repos/realkayo/izify/commits/main' -Headers @{ 'User-Agent' = 'Izify-Installer' } -TimeoutSec 30
        if ($commit.sha -notmatch '^[a-f0-9]{40}$') { throw 'Invalid commit response.' }
        $url = 'https://codeload.github.com/realkayo/izify/zip/' + $commit.sha
        $stream = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 120).RawContentStream
        $stream.Position = 0
        $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Read)
        # Read only approved paths from one snapshot. Never extract the repository to disk.
        foreach ($file in $files) {
            $entry = $archive.GetEntry("izify-$($commit.sha)/$file")
            if (-not $entry -or -not $entry.Length) { throw "Missing or empty file: $file" }
            $inputStream = $entry.Open()
            $copy = [IO.MemoryStream]::new()
            try { $inputStream.CopyTo($copy); $manifest[$file] = $copy.ToArray() }
            finally { $copy.Dispose(); $inputStream.Dispose() }
        }
    } catch {
        throw ('Izify download failed. Retry or extract the project ZIP and run instalar.bat. ' + $_.Exception.Message)
    } finally {
        if ($archive) { $archive.Dispose() }
        if ($stream) { $stream.Dispose() }
    }
}
if ($local) {
    foreach ($file in $files) {
        $manifest[$file] = [IO.File]::ReadAllBytes((Join-Path $SourceRoot $file))
        if (-not $manifest[$file].Length) { throw "Empty package file: $file" }
    }
} else {
    Write-IzifyInstall 'Downloading Izify...'
    Get-IzifyRemotePackage
}
Write-IzifyInstall ($utf8.GetString($manifest['assets/logo.txt']).TrimEnd()) '' -Logo
# Validate support before writing the installation, editing PATH/shortcuts or stopping apps.
if (-not $NoAutoStart) {
    # Load the checked package in memory for the public command under Restricted policy.
    . ([scriptblock]::Create($utf8.GetString($manifest['tools/auto-start.ps1'])))
    . ([scriptblock]::Create($utf8.GetString($manifest['tools/spotify-setup.ps1'])))
    $installation = Initialize-IzifySpotify -RemoveStoreSpotify:$RemoveStoreSpotify
    Write-IzifyInstall ($installation.Label + $(if ($installation.Version) { ' - ' + $installation.Version } else { '' })) 'FOUND'
    $spotifyExe = $installation.Path
}
Write-IzifyInstall 'Copying files...'
foreach ($file in $files) {
    $target = [System.IO.Path]::GetFullPath((Join-Path $Destination $file))
    if (-not $target.StartsWith($Destination + [System.IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid package path.' }
    [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($target))
    [IO.File]::WriteAllBytes($target, $manifest[$file])
}
$shim = '@if /I "%~1"=="uninstall" (powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run.ps1" %* & exit /b)' + "`r`n" +
    '@powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run.ps1" %*' + "`r`n" +
    '@set "IZIFY_EXIT_CODE=%ERRORLEVEL%"' + "`r`n" + '@if not "%IZIFY_EXIT_CODE%"=="0" pause' + "`r`n" + '@exit /b %IZIFY_EXIT_CODE%' + "`r`n"
[System.IO.File]::WriteAllText((Join-Path $Destination 'izify.cmd'), $shim, [System.Text.Encoding]::ASCII)
$ownedFiles = @($files) + @('izify.cmd','Izify.Launcher.exe','spotify-shortcuts.json','auto-start.log','auto-start-status.json','dist/izify.bundle.js','izify-install.json')
$receipt = @{product='Izify'; version=1; root=$Destination; files=$ownedFiles}
[IO.File]::WriteAllText((Join-Path $Destination 'izify-install.json'), ($receipt | ConvertTo-Json -Depth 5), $utf8)
if (-not $NoPath) {
    $current = [Environment]::GetEnvironmentVariable('Path', 'User')
    $entries = @($current -split ';' | Where-Object { $_ })
    if (-not ($entries | Where-Object { $_.TrimEnd('\') -ieq $Destination.TrimEnd('\') })) {
        [Environment]::SetEnvironmentVariable('Path', (($entries + $Destination) -join ';'), 'User')
    }
    if (-not (($env:Path -split ';') | Where-Object { $_.TrimEnd('\') -ieq $Destination.TrimEnd('\') })) { $env:Path += ';' + $Destination }
}
if (-not $NoAutoStart) {
    Write-IzifyInstall 'Building the launcher and setting up auto-start...'
    Stop-IzifyMonitor -Root $Destination
    Build-IzifyLauncher -Root $Destination
    Set-IzifySpotifyShortcuts -Root $Destination
    New-IzifySpotifyShortcuts -Root $Destination -SpotifyPath $spotifyExe
    Install-IzifyAutoStart -Root $Destination
    Write-IzifyInstall 'Restarting Spotify to load Izify...'
    Restart-IzifySpotifyDesktop -SpotifyPath $spotifyExe
}
Write-IzifyInstall ("Izify installed to " + $Destination) 'OK'
if ($NoAutoStart) { Write-IzifyInstall 'Manual mode: izify -Watch.' }
else {
    Write-IzifyInstall 'Auto-start is on for this session and every Windows sign-in.' 'OK'
    Write-IzifyInstall 'Spotify is running. Izify loads into it on its own.' 'OK'
    Write-IzifyInstall 'Done. From now on, just open Spotify from its usual shortcut.' 'OK'
}
Write-IzifyInstall 'To remove it: izify uninstall'
} catch {
    $installFailure = $_
    Write-IzifyInstall $installFailure.Exception.Message 'ERRO'
    if (-not $NoPauseOnError) {
        try { [void](Read-Host 'Install failed. Press Enter to close this window') } catch {}
    }
    throw $installFailure
}
