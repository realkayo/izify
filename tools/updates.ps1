# Windows PowerShell 5.1. Network I/O is asynchronous. The renderer can only
# ask for a check or accept the exact release already offered by this process.
function ConvertTo-IzifyVersion([string]$Text) {
    $value = $Text.Trim()
    if ($value -notmatch '^(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$') {
        throw 'Invalid release version.'
    }
    return [version]$value
}

function New-IzifyUpdater([string]$Root) {
    Add-Type -AssemblyName System.Net.Http
    Add-Type -AssemblyName System.IO.Compression
    $client = [Net.Http.HttpClient]::new()
    $client.DefaultRequestHeaders.UserAgent.ParseAdd('Izify-Updater')
    $client.Timeout = [TimeSpan]::FromSeconds(60)
    $client.MaxResponseContentBufferSize = 32MB
    $installed = (Test-Path -LiteralPath (Join-Path $Root 'izify-install.json') -PathType Leaf) -and
                 -not (Test-Path -LiteralPath (Join-Path $Root 'install.ps1'))
    return @{
        Root=$Root; Client=$client; Installed=$installed; Task=$null; Phase='idle'
        Current=ConvertTo-IzifyVersion ([IO.File]::ReadAllText((Join-Path $Root 'VERSION')))
        NextCheck=[DateTime]::MinValue; LastCheck=[DateTime]::MinValue
        Latest=''; Commit=''; Status='idle'; Reload=$false
    }
}

function Read-IzifyEntry($Archive, [string]$Path) {
    $entry = $Archive.GetEntry($Path)
    if (-not $entry -or $entry.Length -lt 1 -or $entry.Length -gt 8MB) { throw "Invalid package entry: $Path" }
    $stream = $entry.Open()
    $copy = [IO.MemoryStream]::new()
    try {
        $stream.CopyTo($copy)
        return ,$copy.ToArray()
    } finally { $copy.Dispose(); $stream.Dispose() }
}

function Install-IzifyUpdate($Updater, [byte[]]$Bytes) {
    $root = $Updater.Root
    if (-not $Updater.Installed -or (Test-Path -LiteralPath (Join-Path $root 'install.ps1'))) { throw 'Source checkout.' }
    . (Join-Path $root 'tools/uninstall.ps1')
    $receiptPath = Get-IzifyOwnedFile $root 'izify-install.json'
    $receipt = [IO.File]::ReadAllText($receiptPath) | ConvertFrom-Json
    if ($receipt.product -ne 'Izify' -or $receipt.version -ne 1 -or $receipt.root -ine $root) { throw 'Wrong installation.' }
    $stream = [IO.MemoryStream]::new($Bytes)
    $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Read)
    $prefix = 'izify-' + $Updater.Commit + '/'
    $changes = [ordered]@{}
    $backup = @{}
    try {
        $version = ConvertTo-IzifyVersion ([Text.Encoding]::UTF8.GetString((Read-IzifyEntry $archive ($prefix+'VERSION'))))
        $current = ConvertTo-IzifyVersion ([IO.File]::ReadAllText((Join-Path $root 'VERSION')))
        if ($version -le $current -or $version.ToString() -cne $Updater.Latest) { throw 'Release mismatch.' }
        # Parse only the literal runtime list. Never execute the remote installer.
        $source = [Text.Encoding]::UTF8.GetString((Read-IzifyEntry $archive ($prefix+'install.ps1')))
        $tokens=$null; $errors=$null
        $tree = [Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$errors)
        $lists = @($tree.FindAll({param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$files'},$true))
        if ($errors.Count -or $lists.Count -ne 1) { throw 'Invalid runtime list.' }
        $files = @($lists[0].Right.Expression.SafeGetValue())
        foreach ($required in 'VERSION','run.ps1','izify-ui.js','tools/bundle.ps1','tools/updates.ps1','src/ui.css') {
            if ($required -notin $files) { throw "Missing $required." }
        }
        $added = @()
        $total = 0
        foreach ($name in $files) {
            if ($name -isnot [string] -or $name -notmatch '^(VERSION|(?:build|launch|run|uninstall)\.ps1|(?:izify-ui|probe)\.js|(?:tools|src|assets|plugins)/(?:[\w-]+/)*[\w.-]+)$' -or $name.Contains('..')) { throw 'Invalid update path.' }
            if ($name -like 'plugins/*' -or $name -eq 'src/core/plugins.js') { continue }
            $path = Get-IzifyOwnedFile $root $name
            $data = Read-IzifyEntry $archive ($prefix+$name)
            $total += $data.Length
            if ($total -gt 32MB) { throw 'Oversized update.' }
            if ($name -notin $receipt.files) {
                if (Test-Path -LiteralPath $path) { throw 'File not owned by Izify.' }
                $added += $name
            }
            if (Test-Path -LiteralPath $path -PathType Leaf) {
                $backup[$path] = [IO.File]::ReadAllBytes($path)
                if ([Linq.Enumerable]::SequenceEqual($backup[$path],$data)) { continue }
            }
            $changes[$path] = $data
        }
        if ($added.Count) {
            $receipt.files = @($receipt.files) + $added
            $backup[$receiptPath] = [IO.File]::ReadAllBytes($receiptPath)
            $changes[$receiptPath] = [Text.Encoding]::UTF8.GetBytes(($receipt | ConvertTo-Json -Depth 5))
        }
    } finally { $archive.Dispose(); $stream.Dispose() }

    $written = @()
    try {
        # Publish VERSION last so a stopped update can be retried.
        $versionPath = Join-Path $root 'VERSION'
        $ordered = @($changes.Keys | Where-Object { $_ -ine $versionPath }) + $versionPath
        foreach ($path in $ordered) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
            $written += $path
            [IO.File]::WriteAllBytes($path, $changes[$path])
        }
    } catch {
        foreach ($path in $written) {
            try {
                if ($backup.ContainsKey($path)) {
                    if ([IO.File]::Exists($path) -and [Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($path),$backup[$path])) { continue }
                    [IO.File]::WriteAllBytes($path, $backup[$path])
                }
                else { [IO.File]::Delete($path) }
            } catch { Write-Warning 'Could not restore a file. Run instalar.bat to repair Izify.' }
        }
        throw
    }
}

function Step-IzifyUpdater($Updater, [string]$Action) {
    $u = $Updater
    $now = [DateTime]::UtcNow
    try {
        if ($u.Task) {
            if (-not $u.Task.IsCompleted) { return }
            $result = $u.Task.GetAwaiter().GetResult()
            $u.Task = $null
            switch ($u.Phase) {
                'commit' {
                    $sha = ($result | ConvertFrom-Json).sha
                    if ($sha -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid revision.' }
                    $u.Commit = $sha
                    $u.Phase = 'version'
                    $u.Task = $u.Client.GetStringAsync("https://raw.githubusercontent.com/realkayo/izify/$sha/VERSION")
                }
                'version' {
                    $remote = ConvertTo-IzifyVersion $result
                    $u.Latest = $remote.ToString()
                    $u.Status = if ($remote -gt $u.Current) { 'available' } else { 'current' }
                    $u.NextCheck = $now.AddHours(6)
                }
                'apply' {
                    Install-IzifyUpdate $u $result
                    $u.Current = ConvertTo-IzifyVersion $u.Latest
                    $u.Reload = $true
                    $u.Status = 'updated'
                    $u.NextCheck = $now.AddHours(6)
                }
            }
        } elseif ($u.Status -eq 'available' -and $u.Installed -and $Action -ceq ('apply:' + $u.Latest)) {
            $u.Phase = 'apply'
            $u.Status = 'installing'
            $u.Task = $u.Client.GetByteArrayAsync('https://codeload.github.com/realkayo/izify/zip/' + $u.Commit)
        } elseif ($now -ge $u.NextCheck -or ($Action -ceq 'check' -and $now -ge $u.LastCheck.AddSeconds(10))) {
            $u.LastCheck = $now
            $u.Status = 'checking'
            $u.Phase = 'commit'
            $u.Task = $u.Client.GetStringAsync('https://api.github.com/repos/realkayo/izify/commits/main')
        }
    } catch {
        $u.Task = $null
        $u.Status = if ($u.Phase -eq 'apply') { 'failed' } else { 'offline' }
        $u.NextCheck = $now.AddMinutes(30)
        Write-Verbose ('Izify update: ' + $_.Exception.Message)
    }
}

function Get-IzifyPageState([string]$Endpoint) {
    $u = $script:IzifyUpdater
    $poll = "'loaded'"
    if ($u) {
        # Only local state and validated numeric versions reach the renderer.
        $mode = if ($u.Installed) { 'installed' } else { 'source' }
        $poll = "'loaded|' + (window.__izifyUpdates?.poll('$($u.Status)','$($u.Latest)','$mode') || '')"
    }
    $reply = Invoke-IzifyExpression $Endpoint "location.origin !== 'https://xpui.app.spotify.com' ? 'detached' : (!document.documentElement || !document.body) ? 'loading' : (window.__spotifyJsRunner === true && window.izify ? $poll : 'ready')"
    $parts = ([string]$reply).Split('|')
    if ($u -and $parts[0] -eq 'loaded') { Step-IzifyUpdater $u $parts[1] }
    return $parts[0]
}
