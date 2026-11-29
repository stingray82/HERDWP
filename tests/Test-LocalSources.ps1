$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'paths.ps1')
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'local-sources.ps1')
function Assert($ok,$name) { if (!$ok) { throw "FAIL: $name" }; Write-Host "PASS: $name" }
$base=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP mirror & '+[guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $base | Out-Null
    $zip=Join-Path $base 'demo file.zip'; Set-Content -LiteralPath $zip -Value 'fixture'
    $c=@{localPackageSources=@{enabled=$true;fallbackToRemote=$false;mappings=@(@{urlPrefix='https://example.com/packages/';localDirectory=$base},@{urlPrefix='https://example.com/download.php';localDirectory=$base;fileQueryParameter='file'})}}
    Assert ((ResolveLocalZip 'https://example.com/packages/demo%20file.zip?key=SECRET') -eq $zip) 'Direct URL ignores authentication query'
    Assert ((ResolveLocalZip 'https://example.com/download.php?file=demo%20file.zip&key=SECRET') -eq $zip) 'Download script filename query'
    Assert ($null -eq (ResolveLocalZip 'https://example.com.evil.test/packages/demo%20file.zip')) 'Different host not mapped'
    $failed=$false; try { ResolveLocalZip 'https://example.com/download.php?file=..%2Fother.zip' } catch { $failed=$true }; Assert $failed 'Traversal refused'
    $failed=$false; try { ResolveLocalZip 'https://example.com/packages/missing.zip' } catch { $failed=$true }; Assert $failed 'Missing local ZIP fails closed'
    $c.localPackageSources.fallbackToRemote=$true
    Assert ($null -eq (ResolveLocalZip 'https://example.com/packages/missing.zip')) 'Remote fallback permitted'
    Assert (TestPathOverlap $base (Join-Path $base 'cache')) 'Repository overlap detected'
    $c.localPackageSources.enabled=$false
    Assert ($null -eq (ResolveLocalZip 'https://example.com/packages/demo%20file.zip')) 'Disabled mapping'
} finally { if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force } }
