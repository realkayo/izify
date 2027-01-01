# Windows PowerShell 5.1. Only runs after Spotify is opened by the user.
function Get-IzifySpotifyExecutable {
    $desktopExe = Join-Path $env:APPDATA 'Spotify/Spotify.exe'
    if (Test-Path -LiteralPath $desktopExe -PathType Leaf) { return $desktopExe }
    foreach ($proc in @(Get-Process -Name Spotify -ErrorAction SilentlyContinue)) {
        try { if ($proc.Path -and $proc.Path -notmatch '(?i)[\\/]WindowsApps[\\/]' -and [IO.Path]::GetFileName($proc.Path) -ieq 'Spotify.exe') { return $proc.Path } } catch {}
    }
    return $null
}

function Get-IzifySpotifyInstallation {
    param([string]$SpotifyPath)
    if (-not $SpotifyPath) { $SpotifyPath = Get-IzifySpotifyExecutable }
    $kind = 'missing'; $label = 'Spotify not found'; $version = ''
    if ($SpotifyPath) {
        if ($SpotifyPath -match '(?i)[\\/]WindowsApps[\\/]') {
            $kind = 'store'; $label = 'Spotify from the Microsoft Store (not supported)'
        } else {
            $kind = 'desktop'; $label = 'Spotify Desktop (official installer)'
            try { $version = (Get-Item -LiteralPath $SpotifyPath).VersionInfo.ProductVersion } catch {}
        }
    } elseif ((Get-Command Get-AppxPackage -ErrorAction SilentlyContinue) -and (Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue)) {
        # Only the installer can offer to replace the Store client.
        $kind = 'store'; $label = 'Spotify from the Microsoft Store (not supported)'
    }
    [pscustomobject]@{Kind=$kind; Label=$label; Path=$SpotifyPath; Version=$version}
}

function Assert-IzifySpotifyDesktop {
    param([string]$SpotifyPath)
    $installation = Get-IzifySpotifyInstallation -SpotifyPath $SpotifyPath
    if ($installation.Kind -ne 'desktop' -or -not $installation.Path -or -not (Test-Path -LiteralPath $installation.Path -PathType Leaf) -or [IO.Path]::GetFileName($installation.Path) -ine 'Spotify.exe') {
        throw 'Izify requires Spotify Desktop. Run the Izify installer again for automatic setup, or download https://download.scdn.co/SpotifySetup.exe'
    }
    return $installation
}

function Restart-IzifySpotifyDesktop {
    param([Parameter(Mandatory)][string]$SpotifyPath)
    $installation = Assert-IzifySpotifyDesktop -SpotifyPath $SpotifyPath
    $processes = @(Get-Process -Name Spotify -ErrorAction SilentlyContinue | Where-Object {
        try { $_.Path -ieq $installation.Path } catch { $false }
    })
    if ($processes.Count) {
        $processes | Stop-Process -ErrorAction Stop
        $processes | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
        if ($processes | Where-Object { try { -not $_.HasExited } catch { $false } }) { throw 'Could not close Spotify to finish the install. Close it and run the command again.' }
    }
    Start-Process -FilePath $installation.Path -ArgumentList '--remote-debugging-port=9222','--remote-debugging-address=127.0.0.1'
}

function Write-IzifyMonitorStatus {
    param([string]$Root, [string]$State, [string]$Message, [string]$Kind = '')
    $record = @{state=$State; message=$Message; spotifyType=$Kind; time=[DateTime]::UtcNow.ToString('o')}
    $utf8 = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText((Join-Path $Root 'auto-start-status.json'), ($record | ConvertTo-Json -Compress), $utf8)
    $logPath = Join-Path $Root 'auto-start.log'
    if ((Test-Path -LiteralPath $logPath) -and (Get-Item -LiteralPath $logPath).Length -gt 65536) { [IO.File]::WriteAllText($logPath, '') }
    [IO.File]::AppendAllText($logPath, ([DateTime]::UtcNow.ToString('s') + ' [' + $State + '] ' + $Message + [Environment]::NewLine), $utf8)
}

function ConvertTo-IzifyWindowsArgument {
    param([AllowEmptyString()][string]$Value)
    # CommandLineToArgvW quoting; Start-Process joins argument strings itself.
    '"' + (($Value -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}

function Get-IzifySpotifyIcon {
    param([Parameter(Mandatory)][string]$SpotifyPath)
    return $SpotifyPath + ',0'
}

function Build-IzifyLauncher {
    param([Parameter(Mandatory)][string]$Root)
    $output = Join-Path $Root 'Izify.Launcher.exe'
    $temporary = Join-Path $Root ('launcher-' + [Guid]::NewGuid().ToString('N') + '.exe')
    try {
        $source = Join-Path $Root 'tools/launcher.cs'
        $idle = Join-Path $Root 'tools/idle.cs'
        if ($PSVersionTable.PSEdition -eq 'Core') {
            # PowerShell 7 Add-Type cannot emit a Windows GUI application.
            $compiler = Join-Path $env:SystemRoot 'Microsoft.NET/Framework/v4.0.30319/csc.exe'
            & $compiler /nologo /target:winexe /reference:System.Web.Extensions.dll "/out:$temporary" $source $idle
            if ($LASTEXITCODE -ne 0) { throw 'Launcher compilation failed. Run instalar.bat in the extracted ZIP.' }
        } else {
            Add-Type -Path @($source,$idle) -ReferencedAssemblies 'System.dll','System.Web.Extensions.dll' -OutputAssembly $temporary -OutputType WindowsApplication
        }
        Move-Item -LiteralPath $temporary -Destination $output -Force
    } finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force } }
}

function Start-IzifyMonitor {
    param([Parameter(Mandatory)][string]$Root)
    # A second launch still opens Spotify, but doesn't need another PowerShell host.
    $name = 'Local\Izify.Monitor.' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $existing = $null
    if ([Threading.Mutex]::TryOpenExisting($name,[ref]$existing)) {
        $existing.Dispose()
        return
    }
    Start-Process -FilePath (Join-Path $Root 'Izify.Launcher.exe') -ArgumentList '--monitor' -WindowStyle Hidden
}

function Stop-IzifyMonitor {
    param([Parameter(Mandatory)][string]$Root)
    $launcher = Join-Path $Root 'Izify.Launcher.exe'
    foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name='Izify.Launcher.exe'")) {
        if ($process.ExecutablePath -ieq $launcher -and $process.CommandLine -match '\s--monitor\s*$') {
            Stop-Process -Id $process.ProcessId -ErrorAction Stop
            Wait-Process -Id $process.ProcessId -Timeout 5 -ErrorAction SilentlyContinue
        }
    }
    $runner = Join-Path ([IO.Path]::GetFullPath($Root)) 'run.ps1'
    $pattern = '-File\s+"' + [regex]::Escape($runner) + '"\s+-Monitor(?:\s|$)'
    foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'")) {
        if ($process.CommandLine -notmatch '\s-Command\s' -and $process.CommandLine -match $pattern) {
            Stop-Process -Id $process.ProcessId -ErrorAction Stop
        }
    }
}

function New-IzifySpotifyShortcuts {
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$SpotifyPath,
        [string[]]$Directories = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')))
    $shell = New-Object -ComObject WScript.Shell
    $backupPath = Join-Path $Root 'spotify-shortcuts.json'
    $backups = @()
    if (Test-Path -LiteralPath $backupPath) { $backups = @((Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json) | ForEach-Object { $_ }) }
    try {
        foreach ($directory in $Directories | Select-Object -Unique) {
            [void][IO.Directory]::CreateDirectory($directory)
            $path = Join-Path $directory 'Spotify.lnk'
            # Preserve existing Spotify shortcuts, which Set-IzifySpotifyShortcuts updates.
            if (Test-Path -LiteralPath $path) { continue }
            $link = $shell.CreateShortcut($path)
            $link.TargetPath = Join-Path $Root 'Izify.Launcher.exe'
            $link.WorkingDirectory = $Root
            $link.IconLocation = Get-IzifySpotifyIcon -SpotifyPath $SpotifyPath
            $link.Description = 'Spotify with Izify'
            $link.Save()
            if (-not ($backups | Where-Object { $_.path -eq $path })) { $backups += @{path=$path; created=$true} }
        }
        [IO.File]::WriteAllText($backupPath, (ConvertTo-Json -InputObject @($backups) -Depth 4), (New-Object Text.UTF8Encoding($false)))
    } finally { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}

function Get-IzifyMonitorAction {
    param([bool]$Running, [bool]$HasTarget, [double]$Elapsed, [bool]$Notified)
    if (-not $Running) { return 'Idle' }
    if ($HasTarget) { return 'Attach' }
    if ($Elapsed -lt 45 -or $Notified) { return 'Wait' }
    return 'Report'
}

function Install-IzifyAutoStart {
    param([Parameter(Mandatory)][string]$Root,
        [string]$StartupDirectory = [Environment]::GetFolderPath('Startup'),
        [switch]$NoStart)
    $runner = Join-Path ([IO.Path]::GetFullPath($Root)) 'run.ps1'
    if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw 'Installed runner not found.' }
    [void][IO.Directory]::CreateDirectory($StartupDirectory)
    $shell = New-Object -ComObject WScript.Shell
    try {
        $link = $shell.CreateShortcut((Join-Path $StartupDirectory 'Izify.lnk'))
        $link.TargetPath = Join-Path $Root 'Izify.Launcher.exe'
        $link.Arguments = '--monitor'
        $link.WorkingDirectory = $Root
        $link.Description = 'Load Izify whenever Spotify opens'
        $link.Save()
        if (-not $NoStart) {
            Start-IzifyMonitor -Root $Root
        }
    } finally { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}

function Set-IzifySpotifyShortcuts {
    param([Parameter(Mandatory)][string]$Root, [string[]]$Directories = @(
        [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'),
        (Join-Path $env:APPDATA 'Microsoft/Internet Explorer/Quick Launch/User Pinned/TaskBar')))
    $shell = New-Object -ComObject WScript.Shell
    $backups = @(); $backupPath = Join-Path $Root 'spotify-shortcuts.json'
    if (Test-Path -LiteralPath $backupPath) { $backups = @((Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json) | ForEach-Object { $_ }) }
    try {
        foreach ($directory in $Directories | Select-Object -Unique) {
            if (-not $directory -or -not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
            $recursive = $directory -ieq [Environment]::GetFolderPath('Programs')
            foreach ($file in Get-ChildItem -LiteralPath $directory -Filter '*.lnk' -File -Recurse:$recursive -ErrorAction SilentlyContinue) {
                try {
                    $link = $shell.CreateShortcut($file.FullName)
                    $isSpotify = [IO.Path]::GetFileName($link.TargetPath) -ieq 'Spotify.exe'
                    $isIzify = $link.TargetPath -ieq (Join-Path $Root 'Izify.Launcher.exe')
                    if (-not $isSpotify -and -not $isIzify) { continue }
                    if ($isSpotify -and $link.TargetPath -match '(?i)[\\/]WindowsApps[\\/]') { continue }
                    if ($isSpotify -and -not (Test-Path -LiteralPath $link.TargetPath -PathType Leaf)) { continue }
                    if ($file.FullName -ieq (Join-Path ([Environment]::GetFolderPath('Startup')) 'Izify.lnk')) { continue }
                    $original = $link.Arguments
                    if (-not ($backups | Where-Object { $_.path -eq $file.FullName })) {
                        $record = @{path=$file.FullName; target=$link.TargetPath; arguments=$original; created=$false}
                        if ($isSpotify) {
                            $record.backupFile = 'shortcut-backups/' + [Guid]::NewGuid().ToString('N') + '.lnk'
                            [void][IO.Directory]::CreateDirectory((Join-Path $Root 'shortcut-backups'))
                            Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $Root $record.backupFile)
                        }
                        $backups += $record
                    }
                    # Preserve URI and other original arguments; only set our CDP switches.
                    $arguments = $original -replace '--remote-debugging-port(?:=|\s+)\d+', '' -replace '--remote-debugging-address(?:=|\s+)\S+', ''
                    if ($isSpotify) { $link.IconLocation = Get-IzifySpotifyIcon -SpotifyPath $link.TargetPath }
                    $link.TargetPath = Join-Path $Root 'Izify.Launcher.exe'
                    $link.WorkingDirectory = $Root
                    $link.Arguments = $arguments.Trim()
                    $link.Save()
                } catch { Write-Warning ('Could not update Spotify shortcut: ' + $file.Name) }
            }
        }
        [IO.File]::WriteAllText($backupPath, (ConvertTo-Json -InputObject @($backups) -Depth 4), (New-Object Text.UTF8Encoding($false)))
    } finally { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell) }
}

function Disconnect-IzifyMonitor {
    if ($script:IzifyMonitorConnection) {
        Close-IzifyCdp $script:IzifyMonitorConnection
        $script:IzifyMonitorConnection = $null
    }
}

function Resume-IzifyWorker($Updater, [string]$Handoff) {
    # This state comes from the previous worker's stdout, never from Spotify.
    # Validate the fields before using them in a renderer expression or URL.
    $fields = $Handoff.Split('|')
    if ($fields.Count -ne 7 -or $fields[0] -cne 'IZIFY_IDLE' -or
        $fields[1] -cnotmatch '^ws://127\.0\.0\.1:9222/devtools/page/[a-zA-Z0-9_-]+$' -or
        $fields[3] -cnotin @('current','offline','available','updated','failed') -or
        ($fields[4] -and $fields[4] -cnotmatch '^\d{1,6}\.\d{1,6}\.\d{1,6}$') -or
        ($fields[5] -and $fields[5] -cnotmatch '^[0-9a-f]{40}$') -or
        ($fields[3] -eq 'available' -and (-not $fields[4] -or -not $fields[5]))) { return '' }
    try {
        $next = [datetime]::new([long]$fields[2],[DateTimeKind]::Utc)
        $last = [datetime]::new([long]$fields[6],[DateTimeKind]::Utc)
    } catch { return '' }
    $Updater.NextCheck = $next; $Updater.LastCheck = $last
    $Updater.Status = $fields[3]; $Updater.Latest = $fields[4]; $Updater.Commit = $fields[5]
    return $fields[1]
}

function Invoke-IzifyMonitor {
    param([Parameter(Mandatory)][string]$Root, [string]$MutexName, [switch]$Worker)
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    if (-not $MutexName) { $MutexName = 'Local\Izify.Monitor.' + $sid }
    if ($Worker) { $MutexName += '.Worker' }
    $mutex = New-Object Threading.Mutex($false, $MutexName)
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { return }
        $seenAt = $null; $notified = $false; $failures = 0; $lastFailure = ''; $retryAfter = [DateTime]::MinValue
        $bundle = ''; $signature = ''; $loadedTarget = ''; $spotifyKind = ''
        $nextSourceCheck = [DateTime]::MinValue
        $nextDiscovery = [DateTime]::MinValue
        $hasPump = [bool](Get-Command Invoke-IzifyDownloadPump -ErrorAction SilentlyContinue)
        $resume = ''
        if ($Worker -and $env:IZIFY_RESUME) {
            $resume = Resume-IzifyWorker $script:IzifyUpdater $env:IZIFY_RESUME
            $env:IZIFY_RESUME = $null
        }
        while ($true) {
            try {
                # The live socket detects a closed renderer immediately on the next poll.
                # Periodically revalidate the process and target even if the socket survives.
                $discover = -not $script:IzifyMonitorConnection -or [DateTime]::UtcNow -ge $nextDiscovery
                if ($discover) { $processes = @(Get-Process -Name Spotify -ErrorAction SilentlyContinue) }
                if (-not $processes.Count) {
                    Disconnect-IzifyMonitor
                    if ($Worker) {
                        # Let an approved update finish even if Spotify closed during the transfer.
                        $u = $script:IzifyUpdater
                        if ($u.Task -and $u.Phase -eq 'apply') { Step-IzifyUpdater $u '' }
                        if ((-not $u.Task -or $u.Phase -ne 'apply') -and
                            -not @($script:IzifyDownloadJobs.Values | Where-Object { $_.Job.State -in 'Running','NotStarted' }).Count) { return }
                    }
                    $bundle = ''; $signature = ''
                    $seenAt = $null; $notified = $false; $loadedTarget = ''; $spotifyKind = ''; $failures = 0; $retryAfter = [DateTime]::MinValue
                } else {
                    if (-not $seenAt) {
                        $seenAt = [DateTime]::UtcNow
                        $path = $processes | ForEach-Object { try { $_.Path } catch {} } | Where-Object { $_ } | Select-Object -First 1
                        $spotifyKind = (Get-IzifySpotifyInstallation -SpotifyPath $path).Kind
                    }
                    if ($spotifyKind -ne 'desktop') {
                        if (-not $notified) {
                            Write-IzifyMonitorStatus -Root $Root -State 'unsupported' -Message 'The Microsoft Store version is not supported. Install: https://download.scdn.co/SpotifySetup.exe' -Kind $spotifyKind
                            $notified = $true
                        }
                    } else {
                        if ($discover) {
                            $target = Get-SpotifyTarget
                            if (-not $target -or $target.webSocketDebuggerUrl -cne $script:IzifyMonitorConnection.Endpoint) {
                                Disconnect-IzifyMonitor
                            }
                            $nextDiscovery = [DateTime]::UtcNow.AddSeconds(12)
                        }
                        $action = Get-IzifyMonitorAction -Running $true -HasTarget ([bool]$target) -Elapsed (([DateTime]::UtcNow - $seenAt).TotalSeconds) -Notified $notified
                        if ($action -eq 'Report') {
                            # Missing CDP is not permission to terminate an interactive application.
                            $notified = $true
                            $message = 'Spotify is open without debugging. Izify is waiting and left Spotify alone. Quit Spotify from its menu and open it from the Spotify shortcut.'
                            Write-IzifyMonitorStatus -Root $Root -State 'waiting-for-debugger' -Message $message -Kind $spotifyKind
                        } elseif ($action -eq 'Attach' -and [DateTime]::UtcNow -ge $retryAfter) {
                            $seenAt = [DateTime]::UtcNow
                            if (-not $script:IzifyMonitorConnection) {
                                $script:IzifyMonitorConnection = Open-IzifyCdp $target.webSocketDebuggerUrl
                            }
                            $priorStatus = $script:IzifyUpdater.Status
                            $state = Get-IzifyPageState $target.webSocketDebuggerUrl
                            $injected = $false
                            if ($resume -and $resume -ceq $target.webSocketDebuggerUrl -and $state -eq 'loaded') {
                                $loadedTarget = $target.id
                                $nextSourceCheck = [datetime]::MaxValue
                            }
                            $resume = ''
                            if ($state -eq 'detached') { Disconnect-IzifyMonitor; Start-Sleep -Seconds 2; continue }
                            if ($state -eq 'loading') { Start-Sleep -Milliseconds 500; continue }
                            if ($script:IzifyUpdater.Reload) {
                                . (Join-Path $Root 'tools/bundle.ps1')
                                $script:IzifyUpdater.Reload = $false
                                $loadedTarget = ''
                                $signature = ''
                            }
                            # Detect page reloads immediately. Poll files less often in the installed monitor.
                            if ($loadedTarget -ne $target.id -or $state -ne 'loaded' -or $seenAt -ge $nextSourceCheck) {
                                $currentSignature = Get-SourceSignature -Root $Root
                                if ($signature -ne $currentSignature) {
                                    $bundle = Get-IzifyBundle -Root $Root
                                    $signature = $currentSignature
                                    $loadedTarget = ''
                                    $failures = 0
                                }
                                $nextSourceCheck = $seenAt.AddSeconds(15)
                            }
                            if ($loadedTarget -ne $target.id -or $state -ne 'loaded') {
                                Invoke-IzifyExpression $target.webSocketDebuggerUrl $bundle | Out-Null
                                $injected = $true
                                # Encoding the embedded artwork creates large transient strings.
                                # Collect only in this helper after injection, never in the polling loop.
                                if (-not $Worker -and $bundle.Length -gt 1MB) { [GC]::Collect() }
                                $loadedTarget = $target.id
                                Write-IzifyMonitorStatus -Root $Root -State 'loaded' -Message 'Izify loaded. Playback untouched.' -Kind $spotifyKind
                            }
                            $notified = $false
                            $failures = 0
                            if ($hasPump) {
                                Invoke-IzifyDownloadPump -Endpoint $target.webSocketDebuggerUrl -Root $Root
                            }
                            $u = $script:IzifyUpdater
                            # Publish the terminal update status on the next poll before sleeping.
                            if ($Worker -and -not $injected -and $priorStatus -eq $u.Status -and
                                $state -eq 'loaded' -and -not $u.Task -and -not $u.Reload -and
                                $u.NextCheck -gt [datetime]::UtcNow -and -not $script:IzifyDownloadJobs.Count) {
                                [Console]::WriteLine((@('IZIFY_IDLE',$target.webSocketDebuggerUrl,$u.NextCheck.Ticks,
                                    $u.Status,$u.Latest,$u.Commit,$u.LastCheck.Ticks) -join '|'))
                                return
                            }
                        }
                    }
                }
            } catch {
                $lostRenderer = $script:IzifyMonitorConnection -and $script:IzifyMonitorConnection.Socket.State -ne 'Open'
                Disconnect-IzifyMonitor
                if ($lostRenderer) {
                    $seenAt = $null; $loadedTarget = ''; $retryAfter = [DateTime]::MinValue
                    Start-Sleep -Seconds 2
                    continue
                }
                $failures++
                $retryAfter = [DateTime]::UtcNow.AddSeconds([Math]::Min(60, 5 * $failures))
                $message = $_.Exception.Message
                if ($message -ne $lastFailure) {
                    $lastFailure = $message
                    Write-IzifyMonitorStatus -Root $Root -State 'load-error' -Message ('Izify failed to load; Spotify left running. ' + $message) -Kind $spotifyKind
                }
            }
            Start-Sleep -Seconds 2
        }
    } finally {
        if ($owned) { Disconnect-IzifyMonitor; $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}
