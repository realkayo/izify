$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'tools/auto-start.ps1')
. (Join-Path $root 'tools/spotify-setup.ps1')

function Assert-Test($Value, $Message) { if (-not $Value) { throw $Message } }
function Write-IzifyInstall {}
function Get-Process { if ($scenario -eq 'open') { [pscustomobject]@{Path='C:\Program Files\WindowsApps\SpotifyAB.SpotifyMusic\Spotify.exe'} } }
function Get-AppxPackage {
    [CmdletBinding()]param($Name)
    Assert-Test ($Name -eq 'SpotifyAB.SpotifyMusic') 'Wrong Store package query.'
    if ($scenario -eq 'query') { throw 'Appx unavailable' }
    if ($script:store) { [pscustomobject]@{Name=$Name; PackageFullName=$fullName} }
}
function Remove-AppxPackage {
    [CmdletBinding()]param($Package)
    Assert-Test ($Package -eq $fullName) 'Only the current account and exact Spotify package may be targeted.'
    $script:events += 'remove'
    if ($scenario -eq 'denied') { throw 'Access denied' }
    if ($scenario -ne 'remains') { $script:store = $false }
}
function Read-Host {
    $script:events += 'ask'
    if ($scenario -in 'decline','bothKeep','open') { return '' }
    return ' Sim '
}
function Invoke-WebRequest {
    [CmdletBinding()]param($Uri,$OutFile,[switch]$UseBasicParsing,$TimeoutSec)
    Assert-Test ($Uri -eq 'https://download.scdn.co/SpotifySetup.exe') 'Unexpected setup source.'
    $script:events += 'download'
    $script:setupFile = $OutFile
    [IO.File]::WriteAllText($OutFile, 'fixture')
    if ($scenario -eq 'offline') { throw 'Network unavailable' }
}
function Get-AuthenticodeSignature {
    [CmdletBinding()]param($LiteralPath)
    if ($LiteralPath -eq $desktopExe) { $script:events += 'checkDesktop' }
    elseif ($LiteralPath -eq $script:setupFile) { $script:events += 'checkSetup' }
    else { throw 'Unexpected signature check.' }
    $signer = [pscustomobject]@{}
    $signer | Add-Member ScriptMethod GetNameInfo { if ($scenario -eq 'publisher') { return 'Other' }; 'Spotify AB' }
    $status = if ($scenario -eq 'invalid' -or ($scenario -eq 'badClient' -and $LiteralPath -eq $desktopExe)) { 'HashMismatch' } else { 'Valid' }
    [pscustomobject]@{Status=$status; SignerCertificate=$signer}
}
function Start-Process {
    [CmdletBinding()]param($FilePath,[switch]$PassThru)
    $script:events += 'start'
    Assert-Test ($FilePath -eq $script:setupFile -and $PassThru -and (Test-Path -LiteralPath $FilePath)) 'Unexpected installer launch.'
    $exitCode = if ($scenario -eq 'failed') { 42 } else { 0 }
    [pscustomobject]@{HasExited=$true; ExitCode=$exitCode}
}
function Start-Sleep {
    if (Test-Path -LiteralPath $desktopExe) { throw 'Unexpected wait.' }
    [IO.File]::WriteAllText($desktopExe, 'delayed fixture')
}

$fullName = 'SpotifyAB.SpotifyMusic_1.2.3.4_x64__zpdnekdrzrea0'
$fixture = Join-Path $root ('.test-artifacts/spotify setup-' + [guid]::NewGuid().ToString('N'))
function Test-SetupCase($scenario, $expected, $errorPattern = '') {
    $env:APPDATA = Join-Path $fixture $scenario
    $desktopExe = Join-Path $env:APPDATA 'Spotify/Spotify.exe'
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($desktopExe))
    if ($scenario -in 'desktop','bothKeep','bothRemove','open') { [IO.File]::WriteAllText($desktopExe, 'existing fixture') }
    $script:store = $scenario -notin 'missing','desktop'
    $script:setupFile = ''
    $script:events = @()
    $failure = ''
    try { $result = Initialize-IzifySpotify -RemoveStoreSpotify:($scenario -eq 'bothRemove') }
    catch { $failure = $_.Exception.Message }
    Assert-Test (($script:events -join ',') -eq $expected) "Unexpected actions for $scenario ($script:events) $failure"
    Assert-Test (-not $script:setupFile -or -not (Test-Path -LiteralPath $script:setupFile)) "Setup was left behind in $scenario"
    if ($errorPattern) { Assert-Test ($failure -match $errorPattern) "Wrong error in $scenario ($failure)" }
    else { Assert-Test (-not $failure -and $result.Kind -eq 'desktop' -and $result.Path -eq $desktopExe) "Desktop not ready for $scenario ($failure)" }
}
$previousAppData = $env:APPDATA
try {
    Test-SetupCase desktop ''
    Test-SetupCase missing 'download,checkSetup,start,checkDesktop'
    Test-SetupCase migrate 'ask,download,checkSetup,remove,start,checkDesktop'
    Test-SetupCase bothKeep 'ask'
    Test-SetupCase bothRemove 'checkDesktop,remove'
    Test-SetupCase open 'ask' 'Quit it'
    Test-SetupCase decline 'ask' 'Cancelled'
    Test-SetupCase query '' 'Could not check'
    Test-SetupCase offline 'ask,download' 'Network unavailable'
    Test-SetupCase invalid 'ask,download,checkSetup' 'signature'
    Test-SetupCase publisher 'ask,download,checkSetup' 'signature'
    Test-SetupCase denied 'ask,download,checkSetup,remove' 'Access denied'
    Test-SetupCase remains 'ask,download,checkSetup,remove' 'still registered'
    Test-SetupCase failed 'ask,download,checkSetup,remove,start' 'code 42'
    Test-SetupCase badClient 'ask,download,checkSetup,remove,start,checkDesktop' 'signature'
} finally { $env:APPDATA = $previousAppData }
Write-Host 'PASS: Desktop setup, Store consent and scope, signature checks, failure handling and cleanup.'
