# Disposable Windows filesystem fixtures, no database or Herd required.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
foreach ($file in @('paths.ps1','redaction.ps1','management.ps1','bulk-cleanup.ps1','backups.ps1','extras.ps1')) { . (Join-Path $repo $file) }
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
function Reject([scriptblock]$code,[string]$pattern) { try { & $code | Out-Null } catch { if ($_.Exception.Message -match $pattern) { return $true }; throw }; return $false }
InitializeLongPaths
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('hwp-long-'+[guid]::NewGuid().ToString('N'))
try {
    $root=Join-Path $fixture 'sites'; $script:backupRoot=Join-Path $fixture 'backups'
    $c=@{database=@{host='127.0.0.1';port=3306}}
    $src=Join-Path $root 'demo'; $dest=Join-Path $fixture 'copied'; $expanded=Join-Path $fixture 'expanded'
    $deep='wp-content\upgrade\'+(('wordpress-7.2-latest-'+('x'*65))+'\')*3+'asset with spaces & test.txt'
    $long=$src+'\'+$deep
    [HerdWPFiles]::EnsureDirectory($long.Substring(0,$long.LastIndexOf('\')))
    [HerdWPFiles]::WriteNewText($long,'long-path contents')
    [HerdWPFiles]::WriteNewText(($src+'\wp-config.php'),"<?php`ndefine( 'DB_HOST', '127.0.0.1:3306' );")
    [HerdWPFiles]::WriteNewText(($src+'\herdwp-login-token.php'),'excluded')
    [HerdWPFiles]::EnsureDirectory($src+'\empty-dir')
    Assert ($long.Length -gt 260) 'Fixture exceeds MAX_PATH'
    $hash=[HerdWPFiles]::HashFile($long)
    CopySafeTree $src $dest -SkipLogin
    Assert ([HerdWPFiles]::HashFile($dest+'\'+$deep) -eq $hash) 'Long path copy preserves SHA256'
    Assert (!(Test-Path -LiteralPath (Join-Path $dest 'herdwp-login-token.php'))) 'Login token excluded'
    Assert (Test-Path -LiteralPath (Join-Path $dest 'empty-dir')) 'Empty directories preserved'
    $zip=Join-Path $fixture 'long.zip'; [HerdWPFiles]::Compress($dest,$zip); [HerdWPFiles]::Expand($zip,$expanded)
    Assert ([HerdWPFiles]::HashFile($expanded+'\'+$deep) -eq $hash) 'Long path ZIP round trip preserves SHA256'
    Assert (Test-Path -LiteralPath (Join-Path $expanded 'empty-dir')) 'ZIP preserves empty directory'
    RemoveSafeTree $dest; Assert (!(Test-Path -LiteralPath $dest)) 'Long path deletion succeeds'
    Assert ((@(SelectNumberedItems @(1,2,3,4,5) '1,3-5,3') -join ',') -eq '1,3,4,5') 'Shared backup range selection'
    Assert ((@(SelectNumberedItems @(1,2,3) 'all') -join ',') -eq '1,2,3') 'All selection'
    Assert (Reject { SelectNumberedItems @(1,2) '2-1' } 'out of range') 'Reversed range rejected'
    $good=Join-Path $script:backupRoot 'gone-20260101-120000-abcdef'; $foreign=Join-Path $script:backupRoot 'gone-20260102-120000-abcdef'; $broken=Join-Path $script:backupRoot 'broken-20260103-120000-abcdef'; $locked=Join-Path $script:backupRoot 'locked-20260103-120000-abcdef'
    foreach ($p in @($good,$foreign,$broken,$locked)) { [HerdWPFiles]::EnsureDirectory($p+'\files') }
    foreach ($p in @($good,$foreign)) {
        $endpoint=if ($p -eq $good) {'127.0.0.1:3306'} else {'127.0.0.1:3309'}
        Set-Content -LiteralPath (Join-Path $p 'files/wp-config.php') -Value "<?php`ndefine( 'DB_HOST', '$endpoint' );"
        Set-Content -LiteralPath (Join-Path $p 'database.sql') -Value '-- fixture'
        @{format=1;site='gone';url='https://gone.test';db='wp_gone';databaseHost=$endpoint;herdRoot=$root} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $p 'manifest.json')
    }
    CopySafeTree $src (Join-Path $broken 'files')
    $entries=@(GetBackupEntries -IncludeIncomplete)
    Assert ((@($entries | Where-Object Status -EQ 'Orphaned')).Count -eq 1) 'Only current database backup is orphaned'
    Assert ((@($entries | Where-Object Owner -EQ 'Other')).Count -eq 1) 'Foreign metadata endpoint discovered'
    $other=@($entries | Where-Object Owner -EQ 'Other')
    Assert (Reject { RemoveBackupEntries $other } 'ownership not validated') 'Foreign backup deletion refused'
    $lock=[IO.File]::Open((Join-Path $locked 'backup.lock'),[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try { Assert (Reject { ReadBackupEntry (Get-Item -LiteralPath $locked) -IncludeIncomplete } 'in progress or locked') 'Active backup excluded' } finally { $lock.Dispose() }
    $bad=ReadBackupEntry (Get-Item -LiteralPath $broken) -IncludeIncomplete
    Assert (!$bad.Complete -and $bad.Owner -eq 'Unknown') 'Incomplete backup without metadata is unknown'
    $legacy=Join-Path $script:backupRoot 'legacy-20260101-120000-abcdef'
    CopySafeTree $src (Join-Path $legacy 'files')
    Set-Content -LiteralPath (Join-Path $legacy 'database.sql') -Value '-- fixture'
    @{format=1;site='legacy';db='wp_legacy';url='https://legacy.test'} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $legacy 'manifest.json')
    $old=ReadBackupEntry (Get-Item -LiteralPath $legacy)
    Assert ($old.Owner -eq 'Unknown' -and $old.Status -eq 'Unknown owner') 'Legacy config is not used to infer ownership'
    Assert (Reject { RestoreBackup $legacy 'restored' } 'ownership metadata') 'Legacy restore refused'
    Assert (Reject { RemoveBackupEntries @($old) } 'ownership not validated') 'Ordinary prune refuses legacy backup'
    $action='prune'; $UnknownOwner=$true; $All=$true; $Yes=$true; $Preview=$false; $Keep=-1; $Site='legacy'
    Assert (Reject { BackupAction } 'require interactive confirmation') 'Unknown-owner prune cannot bypass confirmation'
    Assert (Test-Path -LiteralPath $legacy) 'Rejected prune preserves legacy backup'
    $UnknownOwner=$false; $All=$false; $Yes=$false; $Site=$null
    RemoveBackupEntries @($old) -OnlyUnknown
    Assert (!(Test-Path -LiteralPath $legacy)) 'Explicit unknown-owner removal succeeds'
    Assert (Reject { ReadBackupEntry (Get-Item -LiteralPath $broken) } 'Incomplete backup') 'Incomplete not restorable'
    RemoveBackupEntries @($bad) -OnlyIncomplete
    Assert (!(Test-Path -LiteralPath $broken)) 'Incomplete long-path backup removed'
    Assert (Test-Path -LiteralPath $foreign) 'Foreign backup preserved'
    function CheckSite($name) { return @{path=$src;db='wp_demo';host='127.0.0.1:3306';url='http://demo.test'} }
    function MakeBackup($name) { throw 'Simulated backup failure' }
    function DbOperation { throw 'Unexpected database mutation' }
    Assert (Reject { RemoveManagedSite demo -SkipConfirmation -PurgeBackups } 'Simulated backup failure') 'Purge cannot bypass failed safety backup'
    Assert ([HerdWPFiles]::HashFile($long) -eq $hash) 'Failed backup leaves source untouched'
    Write-Host 'Fixture tests complete.'
} finally { if (Test-Path -LiteralPath $fixture) { RemoveSafeTree $fixture } }
