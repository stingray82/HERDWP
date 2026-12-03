# HerdWP release bootstrap. Supports Windows PowerShell 5.1.
[CmdletBinding()]
param([ValidatePattern('^v\d+\.\d+\.\d+(?:\.\d+)?$')][string]$Version,[switch]$Check,[switch]$SkipSetup,[switch]$Uninstall,[switch]$AllowPrerelease)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'release-selection.ps1')
if ($Uninstall -and ($Check -or $Version -or $AllowPrerelease)) { throw 'Uninstall cannot be combined with release selection or check.' }
$homeDir=Join-Path $env:LOCALAPPDATA 'HerdWP'
$bin=Join-Path $homeDir 'bin'
$marker=Join-Path $bin '.herdwp-managed'
function AssertManaged {
    if (Test-Path -LiteralPath $bin) {
        if ((Get-Item -LiteralPath $bin -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing linked installation directory.' }
        if (!(Test-Path -LiteralPath $marker -PathType Leaf) -or [IO.File]::ReadAllText($marker) -ne 'stingray82/HERDWP') { throw 'Existing bin is not managed by this installer.' }
        if (@(Get-ChildItem -LiteralPath $bin -File -Filter 'herdwp*.json' | Where-Object Name -notin @('herdwp.conf.example.json','herdwp.project.schema.json')).Count) { throw 'Private configuration found in managed bin; move it outside bin before updating or uninstalling.' }
    }
}
function SetUserPath([bool]$Add) {
    $old=[Environment]::GetEnvironmentVariable('Path','User')
    $parts=@($old -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ine $bin.TrimEnd('\') })
    if ($Add) { $parts+= $bin }
    [Environment]::SetEnvironmentVariable('Path',($parts -join ';'),'User')
}
AssertManaged
if (Test-Path -LiteralPath $homeDir) { if ((Get-Item -LiteralPath $homeDir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing linked HerdWP directory.' } }
if ($Uninstall) {
    if (!(Test-Path -LiteralPath $marker)) { throw 'No managed installation found.' }
    if ((Read-Host 'Remove managed application only (retain config, tools, sites and backups)? Type UNINSTALL') -cne 'UNINSTALL') { return }
    Remove-Item -LiteralPath $bin -Recurse -Force
    SetUserPath $false
    Write-Host 'Application removed. Open a new terminal. User data retained.'; return
}
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$api='https://api.github.com/repos/stingray82/HERDWP/releases/'
$headers=@{'User-Agent'='HerdWP-installer'}
if ($Version) {
    $release=Invoke-RestMethod -Uri ($api+'tags/'+$Version) -Headers $headers
} elseif ($AllowPrerelease) {
    $releases=@(); $page=1
    do {
        $batch=@(Invoke-RestMethod -Uri ($api.TrimEnd('/')+"?per_page=100&page=$page") -Headers $headers | ForEach-Object { $_ })
        $releases+= $batch; $page++
    } while ($batch.Count -eq 100)
    $release=SelectHerdWPRelease $releases -AllowPrerelease
} else {
    $release=Invoke-RestMethod -Uri ($api+'latest') -Headers $headers
}
$tag=[string]$release.tag_name
if ($tag -cnotmatch '^v\d+\.\d+\.\d+(?:\.\d+)?$' -or $release.draft -or ($Version -and $tag -cne $Version) -or (!$Version -and !$AllowPrerelease -and $release.prerelease)) { throw 'Invalid release.' }
$name="HerdWP-$tag.zip"
$installed=if (Test-Path -LiteralPath (Join-Path $bin 'VERSION')) { (Get-Content -LiteralPath (Join-Path $bin 'VERSION') -Raw).Trim() } else { '' }
Write-Host "Installed: $installed | Release: $tag"
if ($Check) { return }
if ($installed -and ([version]$installed.TrimStart('v')) -gt ([version]$tag.TrimStart('v'))) { throw 'Automatic downgrade refused.' }
if ($installed -eq $tag) { Write-Host 'Already installed.'; return }
$null=New-Item -ItemType Directory -Path $homeDir -Force
$work=Join-Path $homeDir ('install-'+[guid]::NewGuid().ToString('N')); $null=New-Item -ItemType Directory -Path $work
$committed=$false
$stage=Join-Path $work 'stage'; $previous=Join-Path $work 'previous'; $zip=Join-Path $work $name
try {
    foreach ($assetName in @($name,$name+'.sha256')) {
        $asset=@($release.assets | Where-Object name -CEQ $assetName)
        $expectedUrl="https://github.com/stingray82/HERDWP/releases/download/$tag/$assetName"
        if ($asset.Count -ne 1 -or $asset[0].browser_download_url -cne $expectedUrl) { throw "Missing or invalid release asset: $assetName" }
        Invoke-WebRequest -UseBasicParsing -Uri $expectedUrl -OutFile (Join-Path $work $assetName)
    }
    $hash=[regex]::Match((Get-Content -LiteralPath ($zip+'.sha256') -Raw),'\A[0-9a-fA-F]{64}\b').Value
    if (!$hash -or (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $hash) { throw 'Release checksum mismatch.' }
    Expand-Archive -LiteralPath $zip -DestinationPath $stage
    foreach ($required in @('herdwp.cmd','herdwp.ps1','install.ps1','setup.ps1','VERSION','herdwp.conf.example.json')) { if (!(Test-Path -LiteralPath (Join-Path $stage $required) -PathType Leaf)) { throw "Missing release file: $required" } }
    if ((Get-Content -LiteralPath (Join-Path $stage 'VERSION') -Raw).Trim() -cne $tag) { throw 'Release version mismatch.' }
    if (Test-Path -LiteralPath (Join-Path $stage 'herdwp.conf.json')) { throw 'Release contains private config.' }
    [IO.File]::WriteAllText((Join-Path $stage '.herdwp-managed'),'stingray82/HERDWP')
    if (Test-Path -LiteralPath $bin) { Move-Item -LiteralPath $bin -Destination $previous }
    try { Move-Item -LiteralPath $stage -Destination $bin; SetUserPath $true }
    catch { if (Test-Path -LiteralPath $bin) { Remove-Item -LiteralPath $bin -Recurse -Force }; if (Test-Path -LiteralPath $previous) { Move-Item -LiteralPath $previous -Destination $bin }; throw }
    $committed=$true
    Write-Host "Installed $tag to $bin. Open a new terminal to use herdwp."
} finally {
    if ((Test-Path -LiteralPath $previous) -and !$committed) { Write-Warning "Previous installation retained at $previous" }
    else { Remove-Item -LiteralPath $work -Recurse -Force }
}
if (!$SkipSetup -and !$env:HERDWP_CONFIG -and !(Test-Path -LiteralPath (Join-Path $homeDir 'herdwp.conf.json'))) { & (Join-Path $bin 'herdwp.ps1') setup }
