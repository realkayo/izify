# Windows PowerShell 5.1. Called only from the Izify installer.
function Get-IzifyStoreSpotify {
    Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction Stop |
        Where-Object { $_.Name -eq 'SpotifyAB.SpotifyMusic' }
}

function Remove-IzifyStoreSpotify {
    param([Parameter(Mandatory)]$Package)
    if ($Package.Name -ne 'SpotifyAB.SpotifyMusic' -or
        $Package.PackageFullName -notmatch '^SpotifyAB\.SpotifyMusic_[a-z0-9._-]+$') {
        throw 'Unexpected Store package. Nothing was removed.'
    }

    Write-IzifyInstall 'Removing Spotify from the Microsoft Store for this Windows account...'
    try {
        Remove-AppxPackage -Package $Package.PackageFullName -ErrorAction Stop
        if (Get-IzifyStoreSpotify) { throw 'The package is still registered.' }
    } catch {
        throw ("Could not remove Store Spotify. Close Spotify, then retry or uninstall it in Windows Settings > Apps. " + $_.Exception.Message)
    }
}

function Assert-IzifySpotifySignature {
    param([Parameter(Mandatory)][string]$Path)
    $signature = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
    if ($signature.Status -ne 'Valid' -or -not $signature.SignerCertificate -or
        $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -ne 'Spotify AB') {
        throw 'Expected a valid Spotify AB signature. The file will not be run.'
    }
}

function Save-IzifySpotifySetup {
    param([string]$Path)
    $ProgressPreference = 'SilentlyContinue'
    Write-IzifyInstall 'Downloading Spotify Desktop from Spotify...'
    Invoke-WebRequest -Uri 'https://download.scdn.co/SpotifySetup.exe' -UseBasicParsing -OutFile $Path -TimeoutSec 120 -ErrorAction Stop
    Assert-IzifySpotifySignature -Path $Path
}

function Install-IzifySpotifyDesktop {
    param([string]$SetupPath, [int]$TimeoutSeconds = 300)
    Write-IzifyInstall 'Installing Spotify Desktop. Finish any prompts in the Spotify installer...'
    $process = Start-Process -FilePath $SetupPath -PassThru -ErrorAction Stop
    $desktopPath = Join-Path $env:APPDATA 'Spotify/Spotify.exe'
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    # The bootstrapper can exit before the installer it launches has finished.
    while ([DateTime]::UtcNow -lt $deadline) {
        if ($process.HasExited) {
            if ($process.ExitCode -ne 0) { throw "Spotify Setup exited with code $($process.ExitCode)." }
            if (Test-Path -LiteralPath $desktopPath -PathType Leaf) {
                Assert-IzifySpotifySignature -Path $desktopPath
                return $desktopPath
            }
        }
        Start-Sleep -Seconds 1
    }
    throw 'Timed out waiting for Spotify Desktop. Finish setup and run Izify again.'
}

function Initialize-IzifySpotify {
    param([switch]$RemoveStoreSpotify)
    $desktop = Get-IzifySpotifyExecutable
    $download = 'https://download.scdn.co/SpotifySetup.exe'
    try {
        $packages = @(Get-IzifyStoreSpotify)
    } catch {
        if (-not $desktop -or $RemoveStoreSpotify) {
            throw ('Could not check the Microsoft Store. Run instalar.bat or use Windows PowerShell 5.1. ' + $_.Exception.Message)
        }
        Write-Warning 'Could not check the Microsoft Store. Keeping the current Desktop installation.'
        $packages = @()
    }
    if ($packages.Count -gt 1) { throw 'Multiple Store packages found. Remove Store Spotify in Windows Settings > Apps and retry.' }
    if ($packages.Count) {
        Write-IzifyInstall 'Spotify from the Microsoft Store was found. Removal can erase its local settings and offline downloads.' 'WARN'
        if (-not $RemoveStoreSpotify) {
            $answer = Read-Host 'Remove Store Spotify for this account and use Spotify Desktop? [y/N]'
            $RemoveStoreSpotify = ([string]$answer).Trim() -match '^(y|yes|s|sim)$'
        }
        if (-not $RemoveStoreSpotify) {
            if (-not $desktop) { throw "Cancelled. Store Spotify was kept. Izify requires Spotify Desktop: $download" }
            if (Get-Process -Name Spotify -ErrorAction SilentlyContinue | Where-Object { $_.Path -match '[\\/]WindowsApps[\\/]' }) {
                throw 'Store Spotify was kept. Quit it before installing Izify with Spotify Desktop.'
            }
            Write-IzifyInstall 'Keeping Store Spotify. Use the Desktop shortcut to open Izify.'
        }
    }

    $setup = $null
    try {
        if (-not $desktop) {
            $setup = Join-Path ([IO.Path]::GetTempPath()) ('Izify-' + [guid]::NewGuid().ToString('N') + '-SpotifySetup.exe')
            # Keep the working Store client if downloading or verifying the replacement fails.
            Save-IzifySpotifySetup -Path $setup
        }
        if ($packages.Count -and $RemoveStoreSpotify) {
            if ($desktop) { Assert-IzifySpotifySignature -Path $desktop }
            Remove-IzifyStoreSpotify -Package $packages[0]
        }
        if ($setup) {
            $desktop = Install-IzifySpotifyDesktop -SetupPath $setup
            Write-IzifyInstall 'Sign in to Spotify after Izify finishes.'
        }
        return Assert-IzifySpotifyDesktop -SpotifyPath $desktop
    } catch {
        throw ($_.Exception.Message + " Desktop installer: $download")
    } finally {
        if ($setup -and (Test-Path -LiteralPath $setup -PathType Leaf)) {
            Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue
        }
    }
}
