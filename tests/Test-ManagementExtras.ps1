# Filesystem-only regression checks; no Herd or DB needed.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'paths.ps1')
. (Join-Path $repo 'redaction.ps1')
. (Join-Path $repo 'management.ps1')
. (Join-Path $repo 'backups.ps1')
. (Join-Path $repo 'extras.ps1')
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP extras & '+[guid]::NewGuid().ToString('N'))
function Assert($ok,$msg) { if (!$ok) { throw "FAIL: $msg" }; Write-Host "PASS: $msg" }
try {
  $c=@{database=@{host='127.0.0.1';port=3306}}
  $root=Join-Path $fixture 'sites'; $script:backupRoot=Join-Path $fixture 'backups'
  $folder=Join-Path $script:backupRoot 'demo-20260101-120000-a123bc'
  $files=Join-Path $folder 'files'
  New-Item -ItemType Directory -Path $root,$files -Force | Out-Null
  Set-Content -LiteralPath (Join-Path $files 'wp-config.php') -Value "<?php`ndefine( 'DB_HOST', '127.0.0.1:3306' );"
  Set-Content -LiteralPath (Join-Path $files '.hidden') -Value 'example'
  Set-Content -LiteralPath (Join-Path $folder 'database.sql') -Value '-- fixture'
  @{format=1;site='demo';db='wp_demo';url='https://demo.test';databaseHost='127.0.0.1:3306';herdRoot=$root} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $folder 'manifest.json')
  CompressBackupFiles $folder
  Assert (TestCompressedFiles $folder) 'ZIP contains config'
  Assert (!(Test-Path -LiteralPath $files)) 'Original files removed after verification'
  $entries=@(GetBackupEntries)
  Assert ($entries.Count -eq 1) 'Compressed backup listed'
  Assert ($entries[0].Status -eq 'Orphaned') 'Orphan classified'
  $expanded=Join-Path $fixture 'expanded'
  [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $folder 'files.zip'),$expanded)
  Assert ((Get-Content -LiteralPath (Join-Path $expanded '.hidden')) -eq 'example') 'Hidden-name file round trips'
  RemoveBackupEntries $entries -OnlyOrphaned
  Assert (!(Test-Path -LiteralPath $folder)) 'Compressed orphan pruned'
  Write-Host 'Fixture tests complete.'
} finally { if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force } }
