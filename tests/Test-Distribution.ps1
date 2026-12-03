$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$entry=Join-Path $root 'herdwp.ps1'
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
$version=(Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()
$result=& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $entry -Version
Assert ($LASTEXITCODE -eq 0 -and ($result -join '') -eq "HerdWP $version") 'Version works without config'
$result=& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $entry -v
Assert ($LASTEXITCODE -eq 0 -and ($result -join '') -eq "HerdWP $version") 'Short version alias'
$ErrorActionPreference='Continue'
$result=& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $entry -NotARealSwitch 2>$null
$ErrorActionPreference='Stop'
Assert ($LASTEXITCODE -ne 0) 'Unknown switch rejected'
$result=& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $entry self-update -Check
Assert ($LASTEXITCODE -ne 0) 'Source checkout update refused'
. (Join-Path $root 'setup.ps1')
$tmp=Join-Path $env:TEMP ('hwp-distribution-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $tmp
try {
    $phar=Join-Path $tmp 'wp-cli.phar'; $sum=Join-Path $tmp 'checksum'
    [IO.File]::WriteAllText($phar,'fixture, not executable')
    $hash=(Get-FileHash -LiteralPath $phar -Algorithm SHA512).Hash
    foreach ($line in @($hash,($hash.ToLowerInvariant()+'  wp-cli-2.12.0.phar'),($hash+' *wp-cli-2.12.0.phar'))) {
        [IO.File]::WriteAllText($sum,($line+"`r`n"),(New-Object Text.UTF8Encoding($true)))
        Assert ((ReadSetupSha512 $sum) -ceq $hash) 'Checksum file parsed'
        AssertSetupPharHash $phar $sum
    }
    foreach ($bad in @('not a checksum',($hash+' wrong.phar'),($hash+"`n"+$hash))) {
        [IO.File]::WriteAllText($sum,$bad)
        $rejected=$false; try { $null=ReadSetupSha512 $sum } catch { $rejected=$true }
        Assert $rejected 'Invalid checksum file rejected'
    }
    [IO.File]::WriteAllText($sum,('0'*128))
    $rejected=$false; try { AssertSetupPharHash $phar $sum } catch { $rejected=$_.Exception.Message -match 'Expected:.*calculated:' }
    Assert $rejected 'Hash mismatch rejected with diagnostics'
    $oldPath=$env:PATH
    try { $env:PATH=$tmp+';'+$oldPath; Assert (@(FindSetupPhars (Join-Path $tmp 'missing.phar')) -contains $phar) 'PHAR discovered on PATH' } finally { $env:PATH=$oldPath }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }

. (Join-Path $root 'release-selection.ps1')
$releases=@(
    [pscustomobject]@{tag_name='v0.9.10';draft=$false;prerelease=$true}
    [pscustomobject]@{tag_name='v0.9.8';draft=$false;prerelease=$true}
    [pscustomobject]@{tag_name='v0.9.7';draft=$false;prerelease=$false}
    [pscustomobject]@{tag_name='v9.0.0';draft=$true;prerelease=$false}
    [pscustomobject]@{tag_name='v99.0.0-rc.1';draft=$false;prerelease=$true}
)
Assert ((SelectHerdWPRelease $releases).tag_name -eq 'v0.9.7') 'Stable selection excludes prereleases and drafts'
Assert ((SelectHerdWPRelease $releases -AllowPrerelease).tag_name -eq 'v0.9.10') 'Opt-in selects highest numeric published version'
Assert ((SelectHerdWPRelease @($releases[0],$releases[2]) -AllowPrerelease).tag_name -eq 'v0.9.10') 'Opt-in includes both release channels'
$rejected=$false; try { $null=SelectHerdWPRelease @($releases[0]) } catch { $rejected=$true }
Assert $rejected 'Stable selection refuses preview-only list'
