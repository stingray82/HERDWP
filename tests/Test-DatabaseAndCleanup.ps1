$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
foreach ($file in @('paths.ps1','redaction.ps1','local-sources.ps1','management.ps1','bulk-cleanup.ps1')) { . (Join-Path $repo $file) }
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
function Reject([scriptblock]$code,[string]$pattern) { try { & $code | Out-Null } catch { if ($_.Exception.Message -match $pattern) { return $true }; throw }; return $false }
Assert (Reject { AssertUniqueConfigKeys '{"mysqlPath":"a","mysqlPath":""}' } 'Duplicate JSON') 'Duplicate config keys rejected'
Assert (Reject { AssertUniqueConfigKeys '{"database":{"port":1,"PORT":2}}' } 'Duplicate JSON') 'Case-insensitive nested duplicate rejected'
Assert (Reject { AssertUniqueConfigKeys '{"a":1,"\u0061":2}' } 'Duplicate JSON') 'Escaped duplicate key rejected'
AssertUniqueConfigKeys '{"a":{"port":1},"b":{"port":2},"items":[{"x":1},{"x":2}],"text":"{\"port\":1}"}'
Assert $true 'Separate objects and quoted text accepted'
$opts=@(GetDumpOptions "  --set-gtid-purged[=name]`n  -y, --no-tablespaces")
Assert ($opts -contains '--set-gtid-purged=OFF' -and $opts -contains '--no-tablespaces') 'MySQL GTID-safe flags'
$opts=@(GetDumpOptions '  --quick')
Assert ($opts -notcontains '--set-gtid-purged=OFF' -and $opts -notcontains '--no-tablespaces') 'Unsupported dump flags omitted'
$names=@('one','two','three','four')
Assert ((@(SelectCleanupNames $names '' '1,3-4,1') -join ',') -eq 'one,three,four') 'Bulk numbered range selection'
Assert ((@(SelectCleanupNames $names 'two,four' '') -join ',') -eq 'two,four') 'Explicit named selection'
Assert ((@(SelectCleanupNames $names '' '' -Everything)).Count -eq 4) 'All eligible selection'
Assert (Reject { SelectCleanupNames $names 'one,missing' '' } 'not eligible') 'Unknown site rejected'
Assert (Reject { SelectCleanupNames $names '' '2-9' } 'out of range') 'Invalid range rejected'
Assert (Reject { SelectCleanupNames $names 'one' '' -Everything } 'not both') 'Ambiguous selection rejected'
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('hwp-db-'+[guid]::NewGuid().ToString('N'))
try {
    $base=$fixture; $root=Join-Path $fixture 'sites'; $port=3309
    $bin=Join-Path $fixture 'bin'; $explicit=Join-Path $fixture 'explicit.exe'
    New-Item -ItemType Directory -Path $bin,(Join-Path $root 'one') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $bin 'mysql.exe') -Value 'fixture'
    Set-Content -LiteralPath (Join-Path $bin 'mysqldump.exe') -Value 'fixture'
    Set-Content -LiteralPath $explicit -Value 'fixture'
    Set-Content -LiteralPath (Join-Path $root 'one/wp-config.php') -Value '<?php // fixture'
    $c=[pscustomobject]@{mysqlPath=$explicit;mysqldumpPath='';database=[pscustomobject]@{host='127.0.0.1';port=3309};tld='test'}
    function FindDatabaseServerDirectory([int]$dbPort) { if ($dbPort -ne 3309) { throw 'Wrong port' }; return $bin }
    Assert ((ResolveSqlTool import).Path -eq $explicit) 'Explicit client path wins'
    Assert ((ResolveSqlTool dump).Path -eq (Join-Path $bin 'mysqldump.exe')) 'Listening server directory supplies dump client'
    $c.mysqlPath=''; Assert ((ResolveSqlTool import).Path -eq (Join-Path $bin 'mysql.exe')) 'Listening server directory supplies import client'
    function WPValue { if ($args[0] -eq 'config' -and $args[2] -eq 'DB_NAME') { return 'wp_one' }; if ($args[0] -eq 'config' -and $args[2] -eq 'DB_HOST') { return '127.0.0.1:3306' }; throw 'Unexpected database connection' }
    Assert (Reject { CheckSite one } 'does not match configured local database') 'Wrong port refused before database query'
    function CheckSite($name) { return @{path=(Join-Path $root $name);db='wp_one';host='127.0.0.1:3309';url='https://one.test'} }
    function RemoveManagedSite { throw 'Preview attempted deletion' }
    $Sites='one'; $Preview=$true; $All=$false; $Yes=$false; $Purge=$true
    BulkCleanup
    Assert (Test-Path -LiteralPath (Join-Path $root 'one/wp-config.php')) 'Bulk preview preserves site'
} finally { if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force } }
