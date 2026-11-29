# Developer tools: project PHP test scripts require explicit opt-in.
function ReadTestSpec($source) {
    $folder=SettingPath $source (Get-Location).Path
    AssertLocalPath $folder
    $manifest=Join-Path $folder 'herdwp.project.json'; AssertLocalPath $manifest
    $m=Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($m.format -ne 1 -or $m.php -notmatch '^\d+\.\d+$' -or (!(TestCoreVersion $m.wordpress.version) -and $m.wordpress.version -notin @('latest','beta','rc')) -or $m.wordpress.locale -notmatch '^[a-zA-Z0-9_]+$' -or $m.database.tablePrefix -notmatch '^[a-zA-Z0-9_]+$' -or $m.database.engine -notin @('mysql','mariadb') -or $null -eq $m.PSObject.Properties['packages'] -or $m.environment.https -isnot [bool] -or $m.environment.debug -isnot [bool] -or $m.environment.permalinks -isnot [string]) { throw 'Invalid project manifest.' }
    $seen=@{}; $themes=0; $activeThemes=0
    foreach ($p in $m.packages) {
        $rel=ProjectPackagePath $p
        if ($seen.ContainsKey($rel)) { throw 'Duplicate package.' }; $seen[$rel]=$true
        if ($p.active -isnot [bool] -or !$p.version) { throw 'Package requires version and boolean active.' }
        if ($p.kind -eq 'plugin' -and ($p.entry -notmatch '^[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*\.php$' -or $p.entry -match '(^|/)\.\.?(/|$)' -or !($p.entry -eq $p.slug -or $p.entry.StartsWith($p.slug+'/')))) { throw 'Invalid plugin entry.' }
        if ($p.kind -eq 'theme') { $themes++; if ($p.active) { $activeThemes++ } }
        if ($p.source -eq 'project') {
            $sourcePath=ProjectSourcePath $folder $p; AssertProjectSource $sourcePath $p
            if ($p.sourcePath) {
                $entry=if ($p.kind -eq 'theme') {'style.css'} elseif ($p.entry -eq $p.slug) {$p.entry} else {$p.entry.Substring($p.slug.Length+1)}
                if (!(Test-Path -LiteralPath (Join-Path $sourcePath $entry) -PathType Leaf) -or !(@($p.sourceFiles | Where-Object { $_ -ceq $entry -or $entry.StartsWith($_+'/',[StringComparison]::Ordinal) }).Count)) { throw 'Project entry file is missing or not allowlisted.' }
            }
        }
        elseif ($p.source -notin @('wordpress.org','private-cache') -or ($p.sha256 -and $p.sha256 -notmatch '^[a-fA-F0-9]{64}$')) { throw 'Invalid package source or hash.' }
    }
    if ($themes -gt 0 -and $activeThemes -ne 1) { throw 'Project requires one active theme when themes are installed.' }
    $null=GetProjectTestScripts $folder $m
    return $m
}
function GetProjectTestScripts($folder,$m) {
    foreach ($rel in @($m.testing.scripts | Where-Object { $_ })) {
        if ($rel -notmatch '^[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*\.php$' -or $rel -match '(^|/)(?:\.|\.\.|\.git|\.env(?:\.[^/]*)?)(/|$)' -or $rel -match '(^|/)wp-config\.php$') { throw 'Unsafe project test script path.' }
        $path=Join-Path $folder $rel; AssertLocalPath $path
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Project test script not found.' }
        $path
    }
}
function GetTestCases($m) {
    $versions=if ($m.testing.matrix.wordpress) { @($m.testing.matrix.wordpress) } else { @($m.wordpress.version) }
    $phps=if ($m.testing.matrix.php) { @($m.testing.matrix.php) } else { @($m.php) }
    if ($m.testing.matrix.database) { throw 'Database matrices are not supported yet; use -Config for each local service.' }
    if ($WordPressVersion) { $versions=@($WordPressVersion) }; if ($PhpVersion) { $phps=@($PhpVersion) }
    foreach ($v in $versions) { if (!(TestCoreVersion $v) -and $v -notin @('latest','beta','rc')) { throw 'Invalid matrix WordPress version.' } }
    foreach ($p in $phps) { if ($p -notmatch '^\d+\.\d+$') { throw 'Invalid matrix PHP version.' } }
    $limit=12; if ($c.testing.maxEnvironments) { $limit=[int]$c.testing.maxEnvironments }; if ($limit -lt 1 -or $limit -gt 100 -or $versions.Count*$phps.Count -gt $limit) { throw 'Matrix exceeds configured environment limit (1-100).' }
    foreach ($v in $versions) { foreach ($p in $phps) { [pscustomobject]@{wordpress=[string]$v;php=[string]$p} } }
}
function GetTestChecks($m) {
    $checks=if ($m.testing.checks) { @($m.testing.checks) } elseif ($c.testing.checks) { @($c.testing.checks) } else { @('core-installed','php-version','plugin-active','php-syntax','bootstrap','debug-log') }
    foreach ($check in $checks) { if ($check -notin @('core-installed','php-version','plugin-active','php-syntax','bootstrap','debug-log','admin-response','rest-api')) { throw "Unknown test check: $check" }; $check }
}
function InvokeHerdChild([string[]]$Arguments,[string]$Runner=(Join-Path $PSScriptRoot 'herdwp.ps1'),[string]$ConfigPath=$Config) {
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $Runner @Arguments -Config $ConfigPath | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "HerdWP child failed (exit $LASTEXITCODE)." }
}
function OpenDeveloperSite($name) {
    if ($name -cnotmatch '^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$') { throw 'Invalid site name.' }
    $path=Join-Path $root $name; AssertLocalPath $path
    if (!(Test-Path -LiteralPath (Join-Path $path 'wp-config.php') -PathType Leaf)) { throw 'No WordPress site.' }
    UseSitePHP $path ''; return (CheckSite $name)
}
function SyncProjectSource($source,$name) {
    $folder=SettingPath $source (Get-Location).Path; $m=ReadTestSpec $folder; $i=OpenDeveloperSite $name
    $packages=@($m.packages | Where-Object source -eq 'project'); if (!$packages.Count) { throw 'No project source packages.' }
    foreach ($p in $packages) {
        $from=ProjectSourcePath $folder $p; $to=Join-Path (Join-Path $i.path 'wp-content') (ProjectPackagePath $p)
        AssertLocalPath $to; AssertTree $to
        if (TestPathOverlap $from $to) { throw 'Source and destination overlap.' }
        ShowText "Sync $($p.kind):$($p.slug) -> $to"
    }
    if ($Preview) { return }
    if (!$Yes -and (Read-Host 'Type SYNC to replace listed installed packages') -cne 'SYNC') { throw 'Sync cancelled.' }
    foreach ($p in $packages) {
        $from=ProjectSourcePath $folder $p; $to=Join-Path (Join-Path $i.path 'wp-content') (ProjectPackagePath $p)
        $id=[guid]::NewGuid().ToString('N'); $stage=$to+'.herdwp-stage-'+$id; $old=$to+'.herdwp-old-'+$id
        try {
            CopyProjectSource $from $stage $p; AssertTree $stage
            Move-Item -LiteralPath $to -Destination $old
            try { Move-Item -LiteralPath $stage -Destination $to } catch { Move-Item -LiteralPath $old -Destination $to; throw }
            RemoveSafeTree $old
        } finally { if (Test-Path -LiteralPath $stage) { RemoveSafeTree $stage } }
    }
}
function InvokeSiteChecks($name,$folder,$expectedPhp) {
    $folder=SettingPath $folder (Get-Location).Path
    $m=ReadTestSpec $folder; $scripts=@(GetProjectTestScripts $folder $m); $i=OpenDeveloperSite $name; $checks=@(GetTestChecks $m)
    if ($scripts.Count -and !$AllowProjectTests) { throw 'Project defines PHP test scripts; review them and pass -AllowProjectTests.' }
    if (!$expectedPhp) { $expectedPhp=$m.php }
    foreach ($check in $checks) {
        switch ($check) {
            'core-installed' { WP core is-installed "--path=$($i.path)" --skip-plugins --skip-themes }
            'php-version' { $actual=(& $script:php -r 'echo PHP_MAJOR_VERSION,chr(46),PHP_MINOR_VERSION;') -join ''; CheckExit 'PHP query failed'; if ($expectedPhp -and $actual -ne $expectedPhp) { throw 'PHP version mismatch.' } }
            'plugin-active' { foreach ($p in $m.packages | Where-Object { $_.kind -eq 'plugin' -and $_.active }) { WP plugin is-active $p.entry "--path=$($i.path)" --skip-plugins --skip-themes } }
            'php-syntax' { foreach ($p in $m.packages | Where-Object source -eq 'project') { $path=Join-Path (Join-Path $i.path 'wp-content') (ProjectPackagePath $p); AssertTree $path; foreach ($f in Get-ChildItem -LiteralPath $path -Recurse -File -Filter '*.php') { & $script:php -l $f.FullName | Out-Null; CheckExit 'PHP lint failed' } } }
            'bootstrap' { WP eval-file (Join-Path $PSScriptRoot 'smoke-bootstrap.php') "--path=$($i.path)" }
            'debug-log' { $log=Join-Path $i.path 'wp-content/debug.log'; if (Test-Path -LiteralPath $log) { AssertLocalPath $log; if (Select-String -LiteralPath $log -Pattern 'PHP (Fatal error|Parse error)|Uncaught (Error|Exception)' -Quiet) { throw 'Fatal or parse error found in debug log.' } } }
            'admin-response' { $r=Invoke-WebRequest -UseBasicParsing -Uri ($i.url+'/wp-login.php') -TimeoutSec 30; if ($r.StatusCode -ne 200) { throw 'Login page HTTP check failed.' } }
            'rest-api' { $r=Invoke-RestMethod -Uri ($i.url+'/?rest_route=/') -TimeoutSec 30; if (!$r.namespaces) { throw 'REST index check failed.' } }
        }
        ShowText "PASS: $check ($name)"
    }
    foreach ($scriptFile in $scripts) { WP eval-file $scriptFile "--path=$($i.path)"; ShowText "PASS: project script $([IO.Path]::GetFileName($scriptFile)) ($name)" }
    if ($scripts.Count -and $checks -contains 'debug-log') { $log=Join-Path $i.path 'wp-content/debug.log'; if (Test-Path -LiteralPath $log) { AssertLocalPath $log; if (Select-String -LiteralPath $log -Pattern 'PHP (Fatal error|Parse error)|Uncaught (Error|Exception)' -Quiet) { throw 'Project test left fatal or parse errors.' } } }
    $actualCore=WPValue core version "--path=$($i.path)" --skip-plugins --skip-themes
    $actualPhp=(& $script:php -r 'echo PHP_VERSION;') -join ''; CheckExit 'PHP query failed'
    return [pscustomobject]@{wordpress=$actualCore;php=$actualPhp}
}
function RunProjectMatrix($source) {
    $folder=SettingPath $source (Get-Location).Path; $m=ReadTestSpec $folder; $mode=GetUnpackMode
    $lockPath=Join-Path $folder 'herdwp.lock.json'
    if ($mode -ne 'latest' -and (Test-Path -LiteralPath $lockPath -PathType Leaf)) {
        AssertLocalPath $lockPath; $lock=Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
        if (!$m.testing.matrix.wordpress -and !$WordPressVersion) { $m.wordpress.version=$lock.wordpress.version }
        if (!$m.testing.matrix.php -and !$PhpVersion) { $m.php=$lock.php }
    }
    $cases=@(GetTestCases $m); $null=GetTestChecks $m
    if ($Preview) { $cases | Format-Table | Out-Host; return }
    if (@(GetProjectTestScripts $folder $m).Count -and !$AllowProjectTests) { throw 'Project defines PHP tests; review them and pass -AllowProjectTests.' }
    if (@($cases | Where-Object { $_.wordpress -match 'beta|rc' }).Count -and !$AllowPrerelease) { throw 'Matrix prereleases require -AllowPrerelease.' }
    if ($Report) { AssertNewReportPath $Report }
    $results=@(); $run=[guid]::NewGuid().ToString('N').Substring(0,12); $n=0
    foreach ($case in $cases) {
        $n++; $name="hwp-test-$run-$n"; $status='passed'; $phase='provision'; $created=$false; $actual=$null
        try {
            $a=@('unpack',$folder,$name,'-NoOpen','-Yes')
            if ($m.testing.matrix.wordpress -or $WordPressVersion) { $a+=@('-WordPressVersion',$case.wordpress) }
            if ($m.testing.matrix.php -or $PhpVersion) { $a+=@('-PhpVersion',$case.php) }
            if ($case.wordpress -match 'beta|rc') { if (!$AllowPrerelease) { throw 'Matrix prereleases require -AllowPrerelease.' }; $a+=@('-AllowPrerelease','-WordPressLocale','en_US') }
            if ($WordPressLocale -and $case.wordpress -notmatch 'beta|rc') { $a+=@('-WordPressLocale',$WordPressLocale) }
            switch ($mode) { 'locked' {$a+='-Locked'} 'flexible' {$a+='-Flexible'} 'latest' {$a+='-Latest'} }
            if ($Redact) { $a+='-Redact' }; if ($NoRedaction) { $a+='-NoRedaction' }
            if ($OfflineCore) { $a+='-OfflineCore' }; if ($OfflinePackages) { $a+='-OfflinePackages' }
            InvokeHerdChild $a; $created=$true; $phase='checks'; $actual=InvokeSiteChecks $name $folder $case.php
            if ((TestCoreVersion $case.wordpress) -and $actual.wordpress -ne $case.wordpress) { throw 'Installed WordPress version mismatch.' }
            if ($Cleanup -or $c.testing.cleanupOnSuccess -eq $true) { $phase='cleanup'; InvokeHerdChild @('delete',$name,'-Purge','-Yes'); $phase='cleaned' } else { $phase='complete' }
        } catch { $status='failed'; ShowText "FAIL: $name ($phase): $($_.Exception.Message)" -ForegroundColor Red }
        $results += [pscustomobject]@{site=$name;wordpress=$case.wordpress;php=$case.php;status=$status;phase=$phase;provisioned=$created;actualWordPress=$actual.wordpress;actualPHP=$actual.php}
    }
    $results | Format-Table | Out-Host
    if ($Report) { SaveTestReport $Report @{format=1;kind='matrix';status=$(if ($results.status -contains 'failed') {'failed'} else {'passed'});results=$results} }
    if ($results.status -contains 'failed') { throw 'One or more matrix environments failed. Failed sites are retained for inspection.' }
}
function AssertNewReportPath($path) {
    $path=SettingPath $path (Get-Location).Path; AssertLocalPath $path
    if (Test-Path -LiteralPath $path) { throw 'Report destination already exists.' }
    if (!(Test-Path -LiteralPath (Split-Path -Parent $path) -PathType Container)) { throw 'Report parent directory does not exist.' }
}
function SaveTestReport($path,$value) {
    $path=SettingPath $path (Get-Location).Path; AssertNewReportPath $path
    WriteProjectJson $path $value
}
