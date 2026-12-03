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
foreach ($removed in @('self-update','uninstall')) {
    $result=& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $entry $removed
    Assert ($LASTEXITCODE -ne 0) 'Removed distribution command refused'
}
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

