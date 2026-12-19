. (Join-Path $PSScriptRoot 'long-paths.ps1')
function PickBundle {
    $items = @(Get-ChildItem -LiteralPath $script:bundleRoot -Filter '*.conf' -File | Sort-Object Name)
    if (!$items.Count) { throw 'No bundles found.' }
    for ($i=0; $i -lt $items.Count; $i++) { ShowText "$($i+1). $($items[$i].BaseName)" }
    $choice = Read-Host "Bundle number (Enter for $($c.defaultBundle))"
    if (!$choice) { return $c.defaultBundle }
    $n=0; if (![int]::TryParse($choice,[ref]$n) -or $n -lt 1 -or $n -gt $items.Count) { throw 'Invalid bundle choice.' }
    return $items[$n-1].BaseName
}
function GetPackage($package) {
    if ($package.Source -eq 'file') { return $package.Value }
    if ($package.Source -eq 'url') {
        $local=ResolveLocalZip $package.Value
        if ($local) { Step 'Using local repository ZIP'; return $local }
    }
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $key=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$($package.Kind)|$($package.Source)|$($package.Value)")))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
    New-Item -ItemType Directory -Path $script:packageRoot -Force | Out-Null
    $zip=Join-Path $script:packageRoot "$key.zip"
    $meta=Join-Path $script:packageRoot "$key.json"
    if ($OfflinePackages) { if (!(Test-Path -LiteralPath $zip)) { throw 'Package not cached.' }; return $zip }
    $version=''; $url=$package.Value
    if ($package.Source -eq 'wp') {
        $slug=$package.Value
        $endpoint=if ($package.Kind -eq 'theme') {'themes'} else {'plugins'}
        $info=Invoke-RestMethod -Uri "https://api.wordpress.org/$endpoint/info/1.2/?action=$($package.Kind)_information&request%5Bslug%5D=$slug" -TimeoutSec 30
        # Windows PowerShell 5.1 may return raw JSON when metadata contains
        # property names that cannot be represented by PSObject.
        if ($info -is [string]) {
            try {
                Add-Type -AssemblyName System.Web.Extensions -ErrorAction Stop
                $parser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
                $parser.MaxJsonLength = [int]::MaxValue
                $info = $parser.DeserializeObject($info)
            } catch {
                throw "Cannot parse WordPress.org package metadata for $slug."
            }
        }
        if ($info -is [System.Collections.IDictionary]) {
            $version=[string]$info['version']; $url=[string]$info['download_link']
        } else {
            $version=[string]$info.version; $url=[string]$info.download_link
        }
        if (!$version -or !$url.StartsWith('https://')) { throw "Cannot resolve package $slug" }
    }
    if (!$RefreshPackages -and (Test-Path -LiteralPath $zip) -and (Test-Path -LiteralPath $meta)) {
        $m=Get-Content -LiteralPath $meta -Raw | ConvertFrom-Json
        if (($package.Source -eq 'wp' -and $m.version -eq $version) -or ($package.Source -eq 'url' -and ((Get-Date).ToUniversalTime() - [datetime]::Parse($m.checked).ToUniversalTime()).TotalHours -lt 24)) { return $zip }
    }
    $tmp=Join-Path $script:packageRoot ('.download-'+[guid]::NewGuid().ToString('N')+'.zip')
    try {
        Step "Caching $($package.Kind) package"
        try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp -TimeoutSec 180 -ErrorAction Stop } catch { throw 'Remote package download failed. Check URL, credentials and connection privately.' }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive=[IO.Compression.ZipFile]::OpenRead($tmp); try { if (!$archive.Entries.Count) { throw 'Empty ZIP.' } } finally { $archive.Dispose() }
        Move-Item -LiteralPath $tmp -Destination $zip -Force
        @{version=$version;checked=(Get-Date).ToUniversalTime().ToString('o')} | ConvertTo-Json | Set-Content -LiteralPath $meta -Encoding UTF8
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
    return $zip
}
function WPValue {
    $ErrorActionPreference='Continue'
    $v=& $script:php '-d' 'memory_limit=1024M' $script:phar @args 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { ShowWarning ([string]$_) } else { $_ } }
    CheckExit 'WP-CLI query failed'; return ($v -join "`n").Trim()
}
function AssertTree($Path) { $null=GetSafeTree $Path }
function SiteInfo([string]$name,[switch]$RequireConfiguredDatabase) {
    if ($name -cnotmatch '^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$') { throw 'Invalid site name.' }
    $path=Join-Path $root $name
    if (!(Test-Path -LiteralPath (Join-Path $path 'wp-config.php') -PathType Leaf)) { throw "No WordPress site: $name" }
    if ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked site directories are refused.' }
    AssertLocalPath $path
    AssertLocalPath (Join-Path $path 'wp-config.php')
    $d=WPValue config get DB_NAME --type=constant "--path=$path"
    $h=WPValue config get DB_HOST --type=constant "--path=$path"
    if ($RequireConfiguredDatabase -and ($d -cne ('wp_'+$name.Replace('-','_')) -or $h -cne "127.0.0.1:$port")) { throw 'Site does not match configured local database.' }
    $u=WPValue option get siteurl --skip-plugins --skip-themes "--path=$path"
    return @{path=$path;db=$d;host=$h;url=$u}
}
function CheckSite([string]$name) {
    $info=SiteInfo $name -RequireConfiguredDatabase
    if ($info.db -ne ('wp_'+$name.Replace('-','_')) -or $info.host -ne "127.0.0.1:$port" -or $info.url -notin @("http://$name.$($c.tld)","https://$name.$($c.tld)")) { throw 'Site does not match configured local database and domain.' }
    return $info
}
function DbOperation($name,$mode) {
    @{host='127.0.0.1';port=$port;user=[string]$c.database.user;password=[string]$c.database.password;name=$name;mode=$mode} | ConvertTo-Json -Compress | & $script:php (Join-Path $PSScriptRoot 'database.php') 2>&1 | ShowNative
    CheckExit "Database $mode failed"
}
function FindDatabaseServerDirectory([int]$dbPort) {
    if ($c.database.host -ne '127.0.0.1') { return }
    try {
        $listeners=@(Get-NetTCPConnection -LocalPort $dbPort -State Listen -ErrorAction Stop | Where-Object { $_.LocalAddress -in @('127.0.0.1','0.0.0.0','::','::1') } | Select-Object -ExpandProperty OwningProcess -Unique)
        $dirs=@(foreach ($owner in $listeners) {
            $proc=Get-CimInstance Win32_Process -Filter "ProcessId = $owner" -ErrorAction Stop
            if ($proc.ExecutablePath -and [IO.Path]::GetFileName($proc.ExecutablePath) -in @('mysqld.exe','mariadbd.exe')) { Split-Path -Parent $proc.ExecutablePath }
        })
        $dirs=@($dirs | Select-Object -Unique)
        if ($dirs.Count -eq 1) { return $dirs[0] }
    } catch { return }
}
function ResolveSqlTool($kind) {
    $configured=if ($kind -eq 'dump') {$c.mysqldumpPath} else {$c.mysqlPath}
    if ($configured) { $exe=SettingPath $configured $base; if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Missing SQL tool: $exe" }; return [pscustomobject]@{Path=$exe;Method='Explicit configuration'} }
    $names=if ($kind -eq 'dump') {@('mysqldump.exe','mariadb-dump.exe')} else {@('mysql.exe','mariadb.exe')}
    $serverDir=FindDatabaseServerDirectory ([int]$c.database.port)
    if ($serverDir) { foreach ($n in $names) { $exe=Join-Path $serverDir $n; if (Test-Path -LiteralPath $exe -PathType Leaf) { return [pscustomobject]@{Path=$exe;Method='Listening database process'} } } }
    foreach ($n in $names) { $cmd=Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if ($cmd) { return [pscustomobject]@{Path=$cmd.Source;Method='PATH fallback (verify compatibility)'} } }
    # Never guess between multiple installed versions. Explicit paths remain the safest fallback.
    $dbngin=Join-Path $env:LOCALAPPDATA 'com.tinyapp.DBngin\Binaries'
    $candidates=@(foreach ($engine in @('mysql','mariadb')) {
        $engineDir=Join-Path $dbngin $engine
        if (Test-Path -LiteralPath $engineDir -PathType Container) { foreach ($version in Get-ChildItem -LiteralPath $engineDir -Directory) { foreach ($n in $names) { $exe=Join-Path $version.FullName ('bin\'+$n); if (Test-Path -LiteralPath $exe -PathType Leaf) { $exe; break } } } }
    })
    if ($candidates.Count -eq 1) { return [pscustomobject]@{Path=$candidates[0];Method='DBngin fallback (verify compatibility)'} }
    throw 'SQL client missing or ambiguous. Set mysqlPath and mysqldumpPath to matching database service binaries.'
}
function SqlTool($kind) { return (ResolveSqlTool $kind).Path }
function GetDumpOptions([string]$helpText) {
    $options=@('--single-transaction','--quick')
    if ($helpText -match '(?im)^\s*(?:-\w,\s*)?--no-tablespaces\b') { $options+='--no-tablespaces' }
    if ($helpText -match '(?im)^\s*(?:-\w,\s*)?--set-gtid-purged\b') { $options+='--set-gtid-purged=OFF' }
    return $options
}
function RunSql($kind,$name,$file) {
    $exe=SqlTool $kind
    $previous=$env:MYSQL_PWD
    try {
        $env:MYSQL_PWD=[string]$c.database.password
        $common=@('--host=127.0.0.1',"--port=$port","--user=$($c.database.user)",'--default-character-set=utf8mb4')
        if ($kind -eq 'dump') {
            $helpText=(& $exe --no-defaults --help 2>$null) -join "`n"; CheckExit 'Cannot inspect database dump capabilities'
            $dumpOptions=@(GetDumpOptions $helpText)
            & $exe @common @dumpOptions "--result-file=$file" $name; CheckExit 'Database export failed'
        }
        else {
            # Stream the SQL file as stdin without PowerShell text encoding or shell redirection.
            $psi=New-Object Diagnostics.ProcessStartInfo
            $psi.FileName=$exe; $psi.UseShellExecute=$false; $psi.RedirectStandardInput=$true
            $arglist=$common+@("--database=$name")
            if (($arglist -join '') -match '["\r\n]') { throw 'Unsupported SQL client argument.' }
            $psi.Arguments=($arglist | ForEach-Object { '"'+$_+'"' }) -join ' '
            $proc=[Diagnostics.Process]::Start($psi)
            try { $inputFile=[IO.File]::OpenRead($file); try { $inputFile.CopyTo($proc.StandardInput.BaseStream) } finally { $inputFile.Dispose(); $proc.StandardInput.Close() }; $proc.WaitForExit(); if ($proc.ExitCode -ne 0) { throw "Database import failed (exit $($proc.ExitCode))" } } finally { $proc.Dispose() }
        }
    } finally { $env:MYSQL_PWD=$previous }
}
function MakeBackup([string]$name) {
    $info=CheckSite $name; AssertTree $info.path; AssertBackupRoot
    if ($script:backupRoot.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Backup directory must be outside Herd web root.' }
    $null=SqlTool 'dump'
    New-Item -ItemType Directory -Path $script:backupRoot -Force | Out-Null
    $dest=Join-Path $script:backupRoot ($name+'-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6))
    $files=Join-Path $dest 'files'; New-Item -ItemType Directory -Path $dest -Force | Out-Null
    $metadata=@{format=1;site=$name;url=$info.url;db=$info.db;databaseHost=$info.host;herdRoot=$root}
    $lockPath=Join-Path $dest 'backup.lock'
    $lock=[IO.File]::Open($lockPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $metadata | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $dest 'backup.pending.json') -Encoding UTF8
        Step "Backing up $name (stop editing during backup)"
        $sql=Join-Path $dest 'database.sql'; RunSql dump $info.db $sql
        if (!(Test-Path -LiteralPath $sql -PathType Leaf) -or (Get-Item -LiteralPath $sql).Length -eq 0) { throw 'Empty SQL dump.' }
        CopySafeTree $info.path $files -SkipLogin
        if (!(Test-Path -LiteralPath (Join-Path $files 'wp-config.php') -PathType Leaf)) { throw 'Missing backup configuration.' }
        if ($Compress -or $c.compressBackups) { CompressBackupFiles $dest }
        # Publish the manifest only after files, SQL and optional archive are complete.
        $metadata | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $dest 'manifest.tmp') -Encoding UTF8
        Move-Item -LiteralPath (Join-Path $dest 'manifest.tmp') -Destination (Join-Path $dest 'manifest.json')
    } finally { $lock.Dispose(); Remove-Item -LiteralPath $lockPath -Force }
    Remove-Item -LiteralPath (Join-Path $dest 'backup.pending.json') -Force
    return $dest
}
function RestoreDirectoryBackup([string]$source,[string]$name) {
    if ($name -cnotmatch '^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$') { throw 'Invalid destination name.' }
    $source=SettingPath $source (Get-Location).Path
    if ($source.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Backup must be outside Herd web root.' }
    AssertTree $source
    $m=ReadBackupMetadata (Join-Path $source 'manifest.json')
    if ((GetBackupOwnership $m).Owner -eq 'Unknown') { throw 'Backup ownership metadata missing or invalid; pre-release backups are not restorable.' }
    if ($m.format -ne 1 -or $m.url -notmatch '^https?://[a-z0-9-]+\.[a-z0-9.-]+$') { throw 'Invalid backup manifest.' }
    $files=Join-Path $source 'files'; $sql=Join-Path $source 'database.sql'
    if (!(Test-Path -LiteralPath (Join-Path $files 'wp-config.php') -PathType Leaf) -or !(Test-Path -LiteralPath $sql -PathType Leaf) -or (Get-Item -LiteralPath $sql).Length -eq 0) { throw 'Incomplete backup.' }
    $dest=Join-Path $root $name; $newdb='wp_'+$name.Replace('-','_')
    if (Test-Path -LiteralPath $dest) { throw 'Destination exists. Restore to a new site name.' }
    $null=SqlTool 'import'; DbOperation $newdb check
    New-Item -ItemType Directory -Path $dest | Out-Null
    CopySafeTree $files $dest
    DbOperation $newdb create
    WP config set DB_NAME $newdb "--path=$dest"
    WP config set DB_HOST "127.0.0.1:$port" "--path=$dest"
    WP config set DB_USER ([string]$c.database.user) "--path=$dest"
    $passLiteral="'"+([string]$c.database.password).Replace("\","\\").Replace("'","\'")+"'"
    WP config set DB_PASSWORD $passLiteral --raw "--path=$dest"
    SetHerdTrust $dest
    RunSql import $newdb $sql
    $newurl="http://$name.$($c.tld)"
    if ($c.https) { & herd secure $name 2>&1 | ShowNative; CheckExit 'HTTPS setup failed'; $newurl="https://$name.$($c.tld)" }
    WP search-replace ([string]$m.url) $newurl --all-tables --skip-columns=guid --skip-plugins --skip-themes "--path=$dest"
    WP option update home $newurl "--path=$dest" --skip-plugins --skip-themes
    WP option update siteurl $newurl "--path=$dest" --skip-plugins --skip-themes
    WP core is-installed "--path=$dest"
    ShowText "Restored: $newurl" -ForegroundColor Green
    if (!$NoOpen -and ($Login -or $c.autoLogin)) { OpenLogin $dest $newurl } elseif (!$NoOpen -and $c.openBrowser) { Start-Process "$newurl/wp-admin/" }
}
function OpenLogin($path,$url) {
    if ($url -notmatch '^https://') { throw 'Auto-login requires HTTPS.' }
    $token=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')
    $file='herdwp-login-'+[guid]::NewGuid().ToString('N')+'.php'
    $sha=[Security.Cryptography.SHA256]::Create(); try { $hash=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($token)))).Replace('-','').ToLowerInvariant() } finally {$sha.Dispose()}
    $expiry=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()+120
    $username=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([string]$c.admin.user))
    $template=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'login-template.php') -Raw
    $template.Replace('__HASH__',$hash).Replace('__EXPIRY__',[string]$expiry).Replace('__USER__',$username) | Set-Content -LiteralPath (Join-Path $path $file) -Encoding ASCII
    Start-Process "$url/${file}?token=$token"
}
function ManageAction {
    switch ($action) {
        'bundles' { Get-ChildItem -LiteralPath $script:bundleRoot -Filter '*.conf' -File | Select-Object -ExpandProperty BaseName; return }
        'list' { Get-ChildItem -LiteralPath $root -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'wp-config.php') } | ForEach-Object { ShowText $_.Name }; return }
        'login' { $i=CheckSite $Site; OpenLogin $i.path $i.url; return }
        'reset' { ResetSite $Site; return }
        'backup' { $b=MakeBackup $Site; ShowText "Backup: $b"; return }
        'clone' { if (!$Target) { throw 'Usage: herdwp clone source destination' }; $b=MakeBackup $Site; RestoreBackup $b $Target; return }
        'restore' {
            if (!$Site) { $entries=@(GetBackupEntries | Where-Object { $_.Complete -and $_.Owner -ne 'Unknown' } | Sort-Object Date,Id -Descending); $chosen=@(SelectBackupEntries $entries -Single); if (!$chosen.Count) { return }; $Site=$chosen[0].Path }
            if (!$Target) { $Target=Read-Host 'New site name (Enter cancels)'; if (!$Target) { return } }
            RestoreBackup $Site $Target; return
        }
        'delete' { RemoveManagedSite $Site -SkipConfirmation:$Yes -PurgeBackups:$Purge; return }
        'cleanup' { BulkCleanup; return }
    }
}

function RemoveManagedSite([string]$name,[switch]$SkipConfirmation,[switch]$PurgeBackups) {
    $i=CheckSite $name; AssertTree $i.path
    if (!$SkipConfirmation -and (Read-Host "Type $name to delete files and database (purge backups: $PurgeBackups)") -cne $name) { throw 'Deletion cancelled.' }
    $b=MakeBackup $name; ShowText "Safety backup: $b"
    $fresh=CheckSite $name; AssertTree $fresh.path
    if ($fresh.path -ne $i.path -or $fresh.db -ne $i.db -or $fresh.host -ne $i.host -or $fresh.url -ne $i.url) { throw 'Site changed after backup; refusing deletion.' }
    if ($i.url.StartsWith('https://')) { & herd unsecure $name 2>&1 | ShowNative; CheckExit 'Herd unsecure failed' }
    DbOperation $i.db drop
    RemoveSafeTree $i.path
    ShowText "Deleted: $name"
    if ($PurgeBackups) { $entries=@(GetBackupEntries | Where-Object { $_.Site -ceq $name -and $_.Owner -eq 'Current' -and $_.Status -eq 'Orphaned' }); ShowBackupEntries $entries; RemoveBackupEntries $entries -OnlyOrphaned }
}
