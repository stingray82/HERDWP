# Run with Windows PowerShell 5.1. Uses disposable fixtures only, no database or Herd.
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP fixture & '+[guid]::NewGuid().ToString('N'))
$repo=Split-Path -Parent $PSScriptRoot
$runner=Join-Path $repo 'herdwp.ps1'
$sites=Join-Path $root 'sites'; $backups=Join-Path $root 'backups'
function Assert($value,$message) { if (!$value) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
function Fixture($site,$stamp,$valid=$true) {
    $id="$site-$stamp-a123bc"; $p=Join-Path $backups $id
    New-Item -ItemType Directory -Path (Join-Path $p 'files') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $p 'files/wp-config.php') -Value "<?php`ndefine( 'DB_HOST', '127.0.0.1:3306' );"
    Set-Content -LiteralPath (Join-Path $p 'database.sql') -Value '-- test dump'
    $meta=@{format=1;site=$site;db=('wp_'+$site.Replace('-','_'));url="https://$site.test";databaseHost='127.0.0.1:3306';herdRoot=$sites}
    $meta | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $p $(if ($valid) {'manifest.json'} else {'backup.pending.json'}))
    return $p
}
try {
    New-Item -ItemType Directory -Path $sites,$backups,(Join-Path $sites 'active') -Force | Out-Null
    $cfg=Join-Path $root 'private config.json'
    @{herdRoot=$sites;backupDirectory=$backups;bundleDirectory=$root;cacheDirectory=(Join-Path $root 'cache');defaultBundle='basic';tld='test';database=@{host='127.0.0.1';port=3306}} | ConvertTo-Json | Set-Content -LiteralPath $cfg
    $old=Fixture 'active' '20260101-120000'; $new=Fixture 'active' '20260102-120000'
    $gone=Fixture 'gone' '20260103-120000'; $broken=Fixture 'broken' '20260104-120000' $false
    & $runner backups -Config $cfg
    & $runner prune -All -Preview -Yes -Config $cfg
    Assert (Test-Path -LiteralPath $gone) 'Preview does not delete'
    & $runner prune -All -Yes -Config $cfg
    Assert (!(Test-Path -LiteralPath $gone)) 'Orphan removed'
    Assert (Test-Path -LiteralPath $old) 'Existing site protected'
    Assert (Test-Path -LiteralPath $broken) 'Incomplete backup protected'
    & $runner prune -Incomplete -All -Preview -Config $cfg
    Assert (Test-Path -LiteralPath $broken) 'Incomplete preview preserves backup'
    & $runner prune -Incomplete -All -Yes -Config $cfg
    Assert (!(Test-Path -LiteralPath $broken)) 'Recognized incomplete backup removed explicitly'
    & $runner prune active -Keep 1 -Yes -Config $cfg
    Assert (!(Test-Path -LiteralPath $old)) 'Retention removes oldest backup'
    Assert (Test-Path -LiteralPath $new) 'Retention keeps newest backup'
    & $runner prune active -Yes -Config $cfg
    Assert (!(Test-Path -LiteralPath $new)) 'Named prune removes backup of existing site'
    Assert (Test-Path -LiteralPath (Join-Path $sites 'active')) 'Pruning never removes site directory'
    Write-Host 'Fixture tests complete.'
} finally { Remove-Item -LiteralPath $root -Recurse -Force }
