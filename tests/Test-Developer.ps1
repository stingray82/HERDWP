$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
foreach ($file in @('paths.ps1','redaction.ps1','local-sources.ps1','management.ps1','projects.ps1','project-modes.ps1','config-upgrade.ps1','developer.ps1')) { . (Join-Path $repo $file) }
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP developer '+[guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $fixture | Out-Null
    $path=Join-Path $fixture 'private.json'; $original='{"projects":{"defaultPackMode":"archives","privatePackages":{"plugin:demo":"secret"}},"custom":false,"admin":{"password":"keep"}}'
    [IO.File]::WriteAllText($path,$original)
    UpgradeConfigFile $path -PreviewOnly
    Assert (([IO.File]::ReadAllText($path) -ceq $original) -and (@(Get-ChildItem -LiteralPath $fixture -Filter '*.bak-*').Count -eq 0)) 'Upgrade preview does not write'
    UpgradeConfigFile $path
    $c=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    Assert ($c.projects.defaultPackMode -eq 'archives' -and $c.projects.defaultUnpackMode -eq 'locked' -and $c.projects.privatePackages.'plugin:demo' -eq 'secret' -and !$c.custom -and $c.admin.password -eq 'keep') 'Existing nested values preserved'
    $backups=@(Get-ChildItem -LiteralPath $fixture -Filter '*.bak-*'); Assert ($backups.Count -eq 1 -and [IO.File]::ReadAllText($backups[0].FullName) -ceq $original) 'Exact config backup'
    UpgradeConfigFile $path; Assert (@(Get-ChildItem -LiteralPath $fixture -Filter '*.bak-*').Count -eq 1) 'Idempotent upgrade'
    $m=ReadTestSpec (Join-Path $repo 'examples/plugin-project')
    Assert (@(GetProjectTestScripts (Join-Path $repo 'examples/plugin-project') $m).Count -eq 1) 'Project functional test path resolved'
    $m.testing.scripts=@('../outside.php'); $failed=$false; try { $null=GetProjectTestScripts $fixture $m } catch { if ($_.Exception.Message -ne 'Unsafe project test script path.') { throw }; $failed=$true }; Assert $failed 'Unsafe test script rejected'
    $m.testing.scripts=@()
    $cases=@(GetTestCases $m); Assert ($cases.Count -eq 2 -and $cases.wordpress -contains 'beta') 'Matrix generated from manifest'
    $PhpVersion='8.5'; Assert (@(GetTestCases $m | Where-Object php -EQ '8.5').Count -eq 2) 'Matrix PHP override'; $PhpVersion=$null
    $c.testing.maxEnvironments=1; $failed=$false; try { $null=GetTestCases $m } catch { if ($_.Exception.Message -notmatch 'Matrix exceeds') { throw }; $failed=$true }; Assert $failed 'Matrix limit enforced'
    $m.testing.checks=@('arbitrary-command'); $failed=$false; try { $null=GetTestChecks $m } catch { if ($_.Exception.Message -notmatch 'Unknown test check') { throw }; $failed=$true }; Assert $failed 'Unknown checks rejected'
    $report=Join-Path $fixture 'result.json'; SaveTestReport $report @{status='passed'}; Assert ((Get-Content -LiteralPath $report -Raw | ConvertFrom-Json).status -eq 'passed') 'JSON report written'
    $failed=$false; try { SaveTestReport $report @{status='failed'} } catch { if ($_.Exception.Message -ne 'Report destination already exists.') { throw }; $failed=$true }; Assert $failed 'Report overwrite refused'
} finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
