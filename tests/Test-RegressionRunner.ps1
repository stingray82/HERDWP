$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
foreach ($file in @('paths.ps1','redaction.ps1','local-sources.ps1','regression.ps1')) { . (Join-Path $repo $file) }
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP regression fixture '+[guid]::NewGuid().ToString('N'))
try {
    # Exercise the real live preparation helper in this fresh PowerShell process.
    New-Item -ItemType Directory -Path $fixture | Out-Null
    $zip=NewRegressionPackage $fixture '1.0.0'
    Assert (Test-Path -LiteralPath $zip -PathType Leaf) 'Regression package created'
    $archive=[IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $entry=$archive.GetEntry('hwp_reg_dependency/hwp_reg_dependency.php')
        Assert ($null -ne $entry) 'Regression package entry present'
        $reader=New-Object IO.StreamReader($entry.Open())
        try { Assert ($reader.ReadToEnd() -match 'Version: 1\.0\.0') 'Regression package version correct' } finally { $reader.Dispose() }
    } finally { $archive.Dispose() }
    $tests=Join-Path $fixture 'tests'; New-Item -ItemType Directory -Path $tests -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $fixture 'herdwp.ps1') -Value '# trusted test release'
    Set-Content -LiteralPath (Join-Path $tests 'Test-Pass.ps1') -Value 'exit 0'
    Set-Content -LiteralPath (Join-Path $tests 'Test-Fail.ps1') -Value 'exit 7'
    $results=@(RunFixtureSuite $fixture 'fixture')
    Assert ($results.Count -eq 2) 'All fixture scripts discovered'
    Assert (($results | Where-Object test -EQ 'Test-Pass.ps1').status -eq 'passed') 'Passing child classified'
    Assert (($results | Where-Object test -EQ 'Test-Fail.ps1').status -eq 'failed') 'Failing child classified'
    Set-Content -LiteralPath (Join-Path $tests 'Test-Broken.ps1') -Value 'function Broken {'
    $failed=$false; try { $null=RunFixtureSuite $fixture 'fixture' } catch { if ($_.Exception.Message -notmatch 'PowerShell parser failed') { throw }; $failed=$true }; Assert $failed 'Parser error detected before tests'
} finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
