$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'tools/updates.ps1')
function Assert-Update($condition,$message) { if (-not $condition) { throw $message } }
function New-TestArchive([switch]$Incomplete) {
    $stream = [IO.MemoryStream]::new()
    $zip = [IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$true)
    foreach ($name in $sourceFiles) {
        if ($Incomplete -and $name -eq 'src/ui.css') { continue }
        $bytes = [IO.File]::ReadAllBytes((Join-Path $root $name))
        if ($name -eq 'VERSION') { $bytes = [Text.Encoding]::UTF8.GetBytes('2.10.0') }
        $target = $zip.CreateEntry('izify-' + $sha + '/' + $name).Open()
        $target.Write($bytes,0,$bytes.Length)
        $target.Dispose()
    }
    $zip.Dispose()
    $result = $stream.ToArray()
    $stream.Dispose()
    return ,$result
}
$dest = Join-Path $root ('.test-artifacts/updates-' + [guid]::NewGuid().ToString('N'))
& (Join-Path $root 'install.ps1') -SourceRoot $root -Destination $dest -NoPath -NoAutoStart -NoPauseOnError
$u = New-IzifyUpdater $dest
$u.Client.Dispose()
$sha = '0123456789abcdef0123456789abcdef01234567'
$sourceFiles = & (Join-Path $root 'tools/prepare-release.ps1') -ProjectRoot $root -ListFiles
$versionFile = Join-Path $dest 'VERSION'
[IO.File]::WriteAllText($versionFile,'2.9.9')
$u.Current = ConvertTo-IzifyVersion '2.9.9'
$plugin = Join-Path $dest 'plugins/example.js'
$settings = Join-Path $dest 'spotify-shortcuts.json'
$ui = Join-Path $dest 'izify-ui.js'
foreach ($file in $plugin,$settings,$ui) { [IO.File]::WriteAllText($file,'test sentinel') }
$script:archiveBytes = New-TestArchive
$script:releaseVersion = '2.10.0'
$script:requests = @()
$u.Client = [pscustomobject]@{}
$u.Client | Add-Member ScriptMethod GetStringAsync {
    param($url)
    $script:requests += $url
    if ($url -eq 'https://api.github.com/repos/realkayo/izify/commits/main') {
        return [Threading.Tasks.Task]::FromResult((@{sha=$sha}|ConvertTo-Json))
    }
    if ($url -ne "https://raw.githubusercontent.com/realkayo/izify/$sha/VERSION") { throw 'Unexpected release URL.' }
    return [Threading.Tasks.Task]::FromResult($script:releaseVersion)
}
$u.Client | Add-Member ScriptMethod GetByteArrayAsync {
    param($url)
    $script:requests += $url
    if ($url -ne "https://codeload.github.com/realkayo/izify/zip/$sha") { throw 'Unexpected ZIP URL.' }
    return [Threading.Tasks.Task]::FromResult($script:archiveBytes)
}
foreach ($step in 1..3) { Step-IzifyUpdater $u '' }
Assert-Update ($u.Status -eq 'available' -and $script:requests.Count -eq 2) 'Must compare versions numerically and check only metadata.'
Step-IzifyUpdater $u 'apply:9.9.9'
Assert-Update ($script:requests.Count -eq 2) 'Renderer must not choose arbitrary releases.'
$rejected = $false
try { Install-IzifyUpdate $u (New-TestArchive -Incomplete) } catch { $rejected = $_.Exception.Message -like '*Invalid package entry*' }
Assert-Update ($rejected -and [IO.File]::ReadAllText($ui) -eq 'test sentinel') 'An incomplete ZIP must not change installed files.'
$locked = Join-Path $dest 'src/ui.css'
[IO.File]::WriteAllText($locked,'locked fixture')
$lock = [IO.File]::Open($locked,'Open','Read','Read')
$blocked = $false
try { Install-IzifyUpdate $u $script:archiveBytes }
catch { $blocked = $true }
finally { $lock.Dispose() }
Assert-Update ($blocked -and [IO.File]::ReadAllText($ui) -eq 'test sentinel' -and [IO.File]::ReadAllText($versionFile) -eq '2.9.9') 'A failed write must roll back earlier replacements.'
Step-IzifyUpdater $u 'apply:2.10.0'
Assert-Update ($u.Status -eq 'installing') 'An approved update must start.'
Step-IzifyUpdater $u ''
Assert-Update ($u.Status -eq 'updated' -and [IO.File]::ReadAllText($versionFile) -eq '2.10.0') 'Approved release was not installed.'
Assert-Update $u.Reload 'The new bundle should load immediately.'
Assert-Update ([IO.File]::ReadAllText($ui) -eq [IO.File]::ReadAllText((Join-Path $root 'izify-ui.js'))) 'UI was not updated.'
foreach ($file in $plugin,$settings) { Assert-Update ([IO.File]::ReadAllText($file) -eq 'test sentinel') 'Local data changed.' }
foreach ($remote in '2.10.0','2.1.0','not-a-version') {
    $script:releaseVersion=$remote
    $u.NextCheck=[DateTime]::MinValue
    foreach ($step in 1..3) { Step-IzifyUpdater $u '' }
    $expect=if ($remote -eq 'not-a-version') { 'offline' } else { 'current' }
    Assert-Update ($u.Status -eq $expect) "Wrong state for $remote."
}
Write-Host 'PASS: version checks, pinned archive, incomplete downloads, approved update, preserved plugins and shortcuts.'
