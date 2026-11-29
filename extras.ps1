# Optional management utilities. Directory and ZIP backups require ownership metadata.
function ShowMenu {
    $runner=Join-Path $PSScriptRoot 'herdwp.ps1'
    while ($true) {
        ShowText "`nHerdWP management" -ForegroundColor Cyan
        ShowText '1 Create site   2 List sites   3 Login   4 Clone   5 Backup'
        ShowText '6 Backups       7 Restore      8 Delete  9 Prune orphaned backups'
        ShowText '20 Clean incomplete backups   21 Clean unknown-owner backups'
        ShowText '10 Doctor       11 Cache       12 Prune cache  13 Reset site   14 Pack   15 Unpack   0 Exit'
        ShowText '16 Regression fixtures   17 Config upgrade preview   18 Matrix preview   19 Bulk cleanup'
        $choice=Read-Host 'Choice'
        $a=@()
        switch ($choice) {
            '0' { return }
            '1' { $n=Read-Host 'New site name'; if (!$n) { continue }; $a=@($n,'-Pick') }
            '2' { $a=@('list') }
            '3' { $a=@('login',(Read-Host 'Site name')) }
            '4' { $a=@('clone',(Read-Host 'Source site'),(Read-Host 'New site')) }
            '5' { $a=@('backup',(Read-Host 'Site name')); if ((Read-Host 'Compress files? [y/N]') -eq 'y') { $a+='-Compress' } }
            '6' { $a=@('backups') }
            '7' { $a=@('restore') }
            '8' { $a=@('delete',(Read-Host 'Site name')) }
            '9' { $a=@('prune') }
            '10' { $a=@('doctor') }
            '11' { $a=@('cache') }
            '12' { $a=@('cache','prune') }
            '13' { $a=@('reset',(Read-Host 'Site name')) }
            '14' { $a=@('pack',(Read-Host 'Site name'),(Read-Host 'Project directory')) }
            '15' { $a=@('unpack',(Read-Host 'Project directory'),(Read-Host 'New site name')) }
            '16' { $a=@('selftest') }
            '17' { $a=@('config','upgrade','-Preview') }
            '20' { $a=@('prune','-Incomplete') }
            '21' { $a=@('prune','-UnknownOwner') }
            '19' { $a=@('cleanup'); if ((Read-Host 'Purge all backups of selected sites? [y/N]') -eq 'y') { $a+='-Purge' } }
            '18' { $a=@('matrix',(Read-Host 'Project directory'),'-Preview') }
            default { if (!$choice) { return }; continue }
        }
        if ($a -contains '') { continue }
        if ($NoRedaction) { $a+='-NoRedaction' }; if ($Redact) { $a+='-Redact' }
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner @a -Config $Config
        if ($LASTEXITCODE -ne 0) { ShowWarning "Command exited with $LASTEXITCODE" }
    }
}
function DoctorAction {
    ShowText "Configuration: $Config"
    ShowHerdTrustStatus
    foreach ($k in @('herdRoot','bundleDirectory','cacheDirectory','wpCliPhar')) {
        if ($c.$k) { $p=SettingPath $c.$k $base; ShowText "$k : $p (exists: $(Test-Path -LiteralPath $p))" }
    }
    foreach ($tool in @('herd','php','wp','tar','git')) {
        $cmd=Get-Command $tool -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { $resolved=if ($cmd.Path) { $cmd.Path } elseif ($cmd.Source) { $cmd.Source } else { $cmd.CommandType }; ShowText "$tool : $resolved" } else { ShowWarning "$tool not found on PATH" }
    }
    & php (Join-Path $PSScriptRoot 'doctor.php') 2>&1 | ShowNative
    if ($c.wpCliPhar) { & php (SettingPath $c.wpCliPhar $base) --info 2>&1 | ShowNative }
    if ($c.database.host -ne '127.0.0.1') { ShowWarning 'Only local DB endpoints supported'; return }
    $dbResult=@(@{host='127.0.0.1';port=[int]$c.database.port;user=[string]$c.database.user;password=[string]$c.database.password;name='wp_doctor';mode='ping'} | ConvertTo-Json -Compress | & php (Join-Path $PSScriptRoot 'database.php') 2>&1)
    $dbExit=$LASTEXITCODE; $dbResult | ShowNative
    $serverMajor=$null; if (($dbResult -join ' ') -match 'server:\s*(\d+)\.') { $serverMajor=$Matches[1] }
    if ($dbExit -ne 0) { ShowWarning 'Database connection failed.' }
    ShowText "Database endpoint: $($c.database.host):$($c.database.port)"
    foreach ($kind in @('import','dump')) {
        try {
            $selected=ResolveSqlTool $kind
            ShowText "SQL $kind executable: $($selected.Path)"
            ShowText "Discovery: $($selected.Method)"
            $clientResult=@(& $selected.Path --version 2>&1); $clientExit=$LASTEXITCODE; $clientResult | ShowNative
            if ($serverMajor -and ($clientResult -join ' ') -match '(?:Distrib|Ver)\s+(\d+)\.') { if ($Matches[1] -ne $serverMajor) { ShowWarning 'Client and server major versions differ; confirm compatibility.' } }
            if ($clientExit -ne 0) { ShowWarning 'Client version query failed.' }
            if ($selected.Method -like '*fallback*') { ShowWarning 'Confirm this client is compatible with the configured server.' }
        } catch { ShowWarning "SQL $kind unavailable: $($_.Exception.Message)" }
    }
}
function AssertCacheLocation($p) {
    $p=[IO.Path]::GetFullPath($p).TrimEnd('\','/')
    $h=(SettingPath $c.herdRoot $base).TrimEnd('\','/')
    $b=if ($c.backupDirectory) { SettingPath $c.backupDirectory $base } else { Join-Path $env:LOCALAPPDATA 'HerdWP\backups' }
    foreach ($other in @($h,$b,$script:bundleRoot,$base,$PSScriptRoot)) {
        $o=[IO.Path]::GetFullPath($other).TrimEnd('\','/'); $sep=[IO.Path]::DirectorySeparatorChar
        if ($p -eq $o -or $o.StartsWith($p+$sep,[StringComparison]::OrdinalIgnoreCase) -or (($other -eq $h -or $other -eq $b -or $other -eq $script:bundleRoot) -and $p.StartsWith($o+$sep,[StringComparison]::OrdinalIgnoreCase))) { throw "Unsafe cache location: $p" }
    }
    $q=$p; while ($q) { if (Test-Path -LiteralPath $q) { $item=Get-Item -LiteralPath $q -Force; if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unsafe cache path: $q" } }; $parent=Split-Path -Parent $q; if ($parent -eq $q) { break }; $q=$parent }
}
function CacheAction {
    if ($Bundle -and $Bundle -ne 'prune') { throw 'Usage: herdwp cache [prune] [-Preview]' }
    $pk=if ($c.packageCacheDirectory) { SettingPath $c.packageCacheDirectory $base } else { Join-Path (Split-Path -Parent $cacheRoot) 'package-cache' }
    AssertCacheLocation $cacheRoot; AssertCacheLocation $pk
    $cr=[IO.Path]::GetFullPath($cacheRoot).TrimEnd('\','/'); $pr=[IO.Path]::GetFullPath($pk).TrimEnd('\','/'); $sep=[IO.Path]::DirectorySeparatorChar
    if ($cr -eq $pr -or $cr.StartsWith($pr+$sep,[StringComparison]::OrdinalIgnoreCase) -or $pr.StartsWith($cr+$sep,[StringComparison]::OrdinalIgnoreCase)) { throw 'Core and package cache paths must not overlap.' }
    $entries=@()
    if (Test-Path -LiteralPath $cacheRoot) {
        foreach ($locale in Get-ChildItem -LiteralPath $cacheRoot -Directory) {
            if ($locale.Name -notmatch '^[a-zA-Z0-9_]+$') { continue }; AssertTree $locale.FullName
            foreach ($version in Get-ChildItem -LiteralPath $locale.FullName -Directory) {
                if ($version.Name -notmatch '^\d+\.\d+(?:\.\d+)?(?:-(?:beta|RC)\d+)?(?:-portable-[a-f0-9]{64}|-p[a-f0-9]{16})?$' -or !(Test-Path -LiteralPath (Join-Path $version.FullName 'wp-includes/version.php'))) { continue }
                $entries+= [pscustomobject]@{Label="Core $($locale.Name)/$($version.Name)";Paths=@($version.FullName);Bytes=[long](Get-ChildItem -LiteralPath $version.FullName -Recurse -File -Force | Measure-Object Length -Sum).Sum}
            }
        }
    }
    if (Test-Path -LiteralPath $pk) {
        foreach ($zip in Get-ChildItem -LiteralPath $pk -File -Filter '*.zip') {
            if ($zip.BaseName -notmatch '^[a-f0-9]{64}$') { continue }; $meta=Join-Path $pk ($zip.BaseName+'.json'); if (!(Test-Path -LiteralPath $meta -PathType Leaf)) { continue }; AssertTree $zip.FullName; AssertTree $meta
            $entries += [pscustomobject]@{Label="Package $($zip.BaseName)";Paths=@($zip.FullName,$meta);Bytes=($zip.Length+(Get-Item -LiteralPath $meta).Length)}
        }
    }
    foreach ($e in $entries) { ShowText ('{0} | {1:N2} MiB' -f $e.Label,($e.Bytes/1MB)) }
    ShowText ('Total: {0} entries, {1:N2} MiB' -f $entries.Count,(($entries | Measure-Object Bytes -Sum).Sum/1MB))
    if ($Bundle -ne 'prune' -or $Preview -or !$entries.Count) { return }
    if (!$Yes -and (Read-Host 'Type CACHE to remove all listed cache entries') -cne 'CACHE') { return }
    foreach ($e in $entries) { foreach ($p in $e.Paths) { AssertTree $p; Remove-Item -LiteralPath $p -Recurse -Force } }
    ShowText 'Cache entries removed; installed sites and WP-CLI own cache untouched.'
}
function TestCompressedFiles($folder) {
    $zip=Join-Path $folder 'files.zip'; if (!(Test-Path -LiteralPath $zip -PathType Leaf)) { return $false }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $a=[IO.Compression.ZipFile]::OpenRead($zip); try { return ($null -ne ($a.Entries | Where-Object { $_.FullName -eq 'wp-config.php' } | Select-Object -First 1)) } finally { $a.Dispose() }
}
function CompressBackupFiles($folder) {
    $files=Join-Path $folder 'files'; $zip=Join-Path $folder 'files.zip'; AssertTree $files
    InitializeLongPaths
    [HerdWPFiles]::Compress($files,$zip)
    if (!(TestCompressedFiles $folder)) { throw 'Compressed backup validation failed; original files retained.' }
    RemoveSafeTree $files
}
function RestoreBackup([string]$source,[string]$name) {
    $source=SettingPath $source (Get-Location).Path; AssertTree $source
    if (TestBackupActive $source) { throw 'Backup is currently in progress.' }
    if (!(Test-Path -LiteralPath (Join-Path $source 'manifest.json') -PathType Leaf)) { throw 'Incomplete backup.' }
    if ((GetBackupOwnership (ReadBackupMetadata (Join-Path $source 'manifest.json'))).Owner -eq 'Unknown') { throw 'Backup ownership metadata missing or invalid; pre-release backups are not restorable.' }
    if ($source.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Backup must be outside Herd web root.' }
    if (Test-Path -LiteralPath (Join-Path $source 'files') -PathType Container) { RestoreDirectoryBackup $source $name; return }
    if (!(TestCompressedFiles $source)) { throw 'Missing valid backup files.' }
    AssertBackupRoot
    $stage=Join-Path $script:backupRoot ('.restore-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $stage | Out-Null
    try {
        foreach ($f in @('manifest.json','database.sql')) { Copy-Item -LiteralPath (Join-Path $source $f) -Destination $stage }
        # ExtractToDirectory refuses entries outside destination and existing duplicate files.
        InitializeLongPaths; [HerdWPFiles]::Expand((Join-Path $source 'files.zip'),(Join-Path $stage 'files'))
        AssertTree (Join-Path $stage 'files'); RestoreDirectoryBackup $stage $name
    } finally { RemoveSafeTree $stage }
}
function ResetSite($name) {
    $i=CheckSite $name; AssertTree $i.path
    $prefix=WPValue config get table_prefix --type=variable "--path=$($i.path)"
    if ($prefix -notmatch '^[a-zA-Z0-9_]+$') { throw 'Invalid table prefix.' }
    if (!$Yes -and (Read-Host "Type $name to erase its database, retain files and reinstall WordPress") -cne $name) { return }
    $b=MakeBackup $name; ShowText "Safety backup: $b"
    # Use existing DB settings validated by CheckSite; ensure configured user matches.
    if ((WPValue config get DB_USER --type=constant "--path=$($i.path)") -cne [string]$c.database.user) { throw 'Database user mismatch.' }
    if ((WPValue config get DB_PASSWORD --type=constant "--path=$($i.path)") -cne [string]$c.database.password) { throw 'Database password mismatch.' }
    DbOperation $i.db drop; DbOperation $i.db create
    WP core install "--path=$($i.path)" "--url=$($i.url)" "--title=$name" "--admin_user=$($c.admin.user)" "--admin_password=$($c.admin.password)" "--admin_email=$($c.admin.email)" --skip-email --skip-plugins --skip-themes
    WP option update permalink_structure '/%postname%/' "--path=$($i.path)" --skip-plugins --skip-themes
    WP rewrite flush "--path=$($i.path)" --skip-plugins --skip-themes
    ShowText 'Reset complete. Existing plugin/theme/upload files retained; previous activation and content settings removed.'
}
