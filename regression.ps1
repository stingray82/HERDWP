# Regression runner: separate child processes, isolated live-test storage and random site names.
function RunFixtureSuite($directory,$label) {
    $directory=SettingPath $directory (Get-Location).Path
    AssertLocalPath $directory
    if (!(Test-Path -LiteralPath (Join-Path $directory 'herdwp.ps1') -PathType Leaf)) { throw 'Release directory must contain herdwp.ps1.' }
    $files=@(Get-ChildItem -LiteralPath $directory -Recurse -File -Filter '*.ps1')
    foreach ($f in $files) {
        $tokens=$null; $errors=$null
        $null=[System.Management.Automation.Language.Parser]::ParseFile($f.FullName,[ref]$tokens,[ref]$errors)
        if ($errors.Count) { throw "PowerShell parser failed: $($f.Name): $($errors[0].Message)" }
    }
    $tests=@(Get-ChildItem -LiteralPath (Join-Path $directory 'tests') -File -Filter 'Test-*.ps1' | Sort-Object Name)
    if (!$tests.Count) { throw 'No fixture tests found.' }
    foreach ($f in $tests) {
        ShowText "[$label] $($f.Name)"
        & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $f.FullName | Out-Host
        [pscustomobject]@{release=$label;test=$f.Name;status=$(if ($LASTEXITCODE -eq 0) {'passed'} else {'failed'})}
    }
}
function NewRegressionPackage($work,$version) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $parent=Join-Path $work ('dependency-'+$version); $folder=Join-Path $parent 'hwp_reg_dependency'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $text="<?php`n/*`nPlugin Name: HerdWP Regression Dependency`nVersion: $version`n*/`n"
    [IO.File]::WriteAllText((Join-Path $folder 'hwp_reg_dependency.php'),$text,(New-Object Text.UTF8Encoding($false)))
    $zip=Join-Path $work ('dependency-'+$version+'.zip')
    $archive=[IO.Compression.ZipFile]::Open($zip,[IO.Compression.ZipArchiveMode]::Create)
    try { $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,(Join-Path $folder 'hwp_reg_dependency.php'),'hwp_reg_dependency/hwp_reg_dependency.php') } finally { $archive.Dispose() }
    return $zip
}
function AssertRegressionSite($name,$expectedCore,$expectedDependency,[bool]$active=$true) {
    $i=OpenDeveloperSite $name
    $inventory=WPValue eval-file (Join-Path $PSScriptRoot 'project-inventory.php') --skip-plugins --skip-themes "--path=$($i.path)" | ConvertFrom-Json
    $dependency=@($inventory.packages | Where-Object slug -EQ 'hwp_reg_dependency')
    $plugin=@($inventory.packages | Where-Object slug -EQ 'example-plugin')
    if ($expectedCore -and $inventory.wordpress.version -ne $expectedCore) { throw 'Unexpected WordPress version in regression site.' }
    if ($dependency.Count -ne 1 -or $dependency[0].version -ne $expectedDependency -or $dependency[0].active -ne $active -or $plugin.Count -ne 1 -or $plugin[0].active -ne $active) { throw 'Regression plugin inventory or activation mismatch.' }
    return $inventory
}
function RunLiveRegression($directory,$label) {
    $runner=Join-Path $directory 'herdwp.ps1'
    $fixture=Join-Path $directory 'examples/plugin-project'
    $id=[guid]::NewGuid().ToString('N').Substring(0,12)
    $work=Join-Path $env:LOCALAPPDATA ('HerdWP\r-'+$id)
    AssertLocalPath $work
    foreach ($protected in @((SettingPath $c.herdRoot $base),$cacheRoot,$script:packageRoot,$script:packageVault,$script:backupRoot,$script:bundleRoot)) { if ($protected -and (TestPathOverlap $work $protected)) { throw 'Regression storage overlaps managed directory.' } }
    foreach ($mapping in @(LocalSourceMappings)) { if (TestPathOverlap $work $mapping.Directory) { throw 'Regression storage overlaps package repository.' } }
    New-Item -ItemType Directory -Path $work | Out-Null
    $private=Join-Path $work 'private.json'
    $a="hwp-reg-$id-a"; $b="hwp-reg-$id-b"; $d="hwp-reg-$id-c"; $e="hwp-reg-$id-d"; $f="hwp-reg-$id-e"; $g="hwp-reg-$id-f"
    $sites=@($a,$b,$d,$e,$f,$g); $packed=Join-Path $work 'project'; $phase='prepare'; $status='passed'; $completed=@()
    try {
        $cfg=Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json
        foreach ($key in @('herdRoot','wpCliPhar','bundleDirectory','mysqlPath','mysqldumpPath')) { if ($cfg.$key) { $cfg.$key=SettingPath $cfg.$key $base } }
        $storage=@{cacheDirectory='c';packageCacheDirectory='p';packageVaultDirectory='v';backupDirectory='b'}
        foreach ($key in $storage.Keys) { $cfg | Add-Member NoteProperty $key (Join-Path $work $storage[$key]) -Force }
        $cfg | Add-Member NoteProperty localPackageSources ([pscustomobject]@{enabled=$false;mappings=@()}) -Force
        $cfg | Add-Member NoteProperty projects ([pscustomobject]@{defaultPackMode='manifest';defaultUnpackMode='locked';generateGitignore=$true;privatePackages=[pscustomobject]@{}}) -Force
        $cfg | Add-Member NoteProperty autoLogin $false -Force; $cfg | Add-Member NoteProperty openBrowser $false -Force
        if (Test-Path -LiteralPath (Join-Path $directory 'local-https.ps1') -PathType Leaf) { $cfg | Add-Member NoteProperty localHttps ([pscustomobject]@{trustHerdCA=$true;caCertificate=(HerdCAPath)}) -Force }
        $cfg | Add-Member NoteProperty compressBackups $false -Force; $cfg | Add-Member NoteProperty https $true -Force
        $cfg.admin=[pscustomobject]@{user='admin';password=([guid]::NewGuid().ToString('N'));email='regression@example.invalid'}
        $root=$cfg.herdRoot; $port=[int]$cfg.database.port; $script:phar=$cfg.wpCliPhar
        $script:php=(& php -r 'echo PHP_BINARY;') -join ''; CheckExit 'Cannot locate PHP'
        $zip1=NewRegressionPackage $work '1.0.0'; $zip2=NewRegressionPackage $work '2.0.0'
        $hash1=(Get-FileHash -LiteralPath $zip1).Hash.ToLowerInvariant(); $hash2=(Get-FileHash -LiteralPath $zip2).Hash.ToLowerInvariant()
        $cfg.projects.privatePackages | Add-Member NoteProperty 'plugin:hwp_reg_dependency' $zip2
        WriteProjectJson $private $cfg
        AssertTree $fixture; $source=Join-Path $work 'source'; Copy-Item -LiteralPath $fixture -Destination $source -Recurse
        $manifest=Join-Path $source 'herdwp.project.json'; $spec=Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
        $spec.packages=@($spec.packages)+@([pscustomobject]@{kind='plugin';slug='hwp_reg_dependency';entry='hwp_reg_dependency/hwp_reg_dependency.php';version='1.0.0';active=$true;source='private-cache';sha256=$hash1})
        WriteProjectJson $manifest $spec
        $phase='import'; InvokeHerdChild @('cache','import',$zip1) $runner $private
        $completed+=$phase
        $phase='provision'; InvokeHerdChild @('unpack',$source,$a,'-NoOpen','-Yes') $runner $private
        $original=AssertRegressionSite $a '' '1.0.0'; $coreVersion=$original.wordpress.version
        if ($original.php -ne $spec.php) { throw 'Regression PHP isolation mismatch.' }; $completed+=$phase
        if (Test-Path -LiteralPath (Join-Path $directory 'developer.ps1') -PathType Leaf) {
            $phase='manifest-validation'; InvokeHerdChild @('validate',$source) $runner $private; $completed+=$phase
            $phase='functional-check'; InvokeHerdChild @('check',$source,$a,'-AllowProjectTests') $runner $private; $completed+=$phase
            $phase='source-sync'; $sourceFile=Join-Path $source 'includes/example.php'; $installed=Join-Path (Join-Path $root $a) 'wp-content/plugins/example-plugin/includes/example.php'
            Add-Content -LiteralPath $sourceFile -Value "// Regression source marker $id"
            $before=(Get-FileHash -LiteralPath $installed).Hash
            InvokeHerdChild @('sync',$source,$a,'-Preview') $runner $private
            if ((Get-FileHash -LiteralPath $installed).Hash -ne $before) { throw 'Sync preview modified installed source.' }
            InvokeHerdChild @('sync',$source,$a,'-Yes') $runner $private
            if ((Get-FileHash -LiteralPath $installed).Hash -ne (Get-FileHash -LiteralPath $sourceFile).Hash) { throw 'Source sync mismatch.' }
            InvokeHerdChild @('check',$source,$a,'-AllowProjectTests') $runner $private; $completed+=$phase
            $phase='matrix'; $matrixReport=Join-Path $work 'matrix.json'
            InvokeHerdChild @('test',$source,'-WordPressVersion',$coreVersion,'-PhpVersion',$spec.php,'-AllowProjectTests','-Cleanup','-Report',$matrixReport) $runner $private
            $matrix=Get-Content -LiteralPath $matrixReport -Raw | ConvertFrom-Json
            if (@($matrix.results).Count -ne 1 -or $matrix.results[0].status -ne 'passed' -or $matrix.results[0].phase -ne 'cleaned') { throw 'Matrix report mismatch.' }; $completed+=$phase
        }
        $phase='pack'; InvokeHerdChild @('pack',$a,$packed,'-Portable','-IncludeSource','plugin:example-plugin','-Yes') $runner $private
        $lock=Join-Path $packed 'herdwp.lock.json'; $locked=Get-Content -LiteralPath $lock -Raw | ConvertFrom-Json
        if (!$locked.coreSha256 -or !(GetEmbeddedArchive $packed ('herdwp-packages/'+$hash1+'.zip') $hash1)) { throw 'Portable output is missing a locked archive.' }; $completed+=$phase
        # Use a fresh cache and vault, without deleting any of the originals.
        foreach ($key in @('cacheDirectory','packageCacheDirectory','packageVaultDirectory')) { $cfg.$key=Join-Path $work ('o'+$storage[$key]) }
        WriteProjectJson $private $cfg
        $phase='offline-unpack'; InvokeHerdChild @('unpack',$packed,$b,'-OfflineCore','-OfflinePackages','-NoOpen','-Yes') $runner $private
        $reconstructed=AssertRegressionSite $b $coreVersion '1.0.0'
        if ($reconstructed.php -ne $original.php) { throw 'Portable PHP isolation mismatch.' }; $completed+=$phase
        if (Test-Path -LiteralPath (Join-Path $directory 'local-https.ps1') -PathType Leaf) {
            $phase='local-https'; InvokeHerdChild @('ssl','check',$b,'-Peer',$a) $runner $private; $completed+=$phase
        }
        $phase='flexible-unpack'; $flex=Join-Path $work 'flexible-project'; Copy-Item -LiteralPath $packed -Destination $flex -Recurse
        Remove-Item -LiteralPath (Join-Path $flex ('herdwp-packages/'+$hash1+'.zip')) -Force
        InvokeHerdChild @('unpack',$flex,$f,'-Flexible','-NoOpen','-Yes') $runner $private
        $null=AssertRegressionSite $f $coreVersion '2.0.0'; $completed+=$phase
        $phase='latest-unpack'; InvokeHerdChild @('unpack',$packed,$g,'-Latest','-NoOpen','-Yes') $runner $private
        $null=AssertRegressionSite $g $coreVersion '2.0.0'; $completed+=$phase
        $phase='update-preview'; $oldHash=(Get-FileHash -LiteralPath $lock).Hash
        InvokeHerdChild @('update',$packed,'-Preview') $runner $private
        if ((Get-FileHash -LiteralPath $lock).Hash -ne $oldHash) { throw 'Preview changed project lock.' }; $completed+=$phase
        $phase='update-lock'; InvokeHerdChild @('update',$packed,'-Yes') $runner $private
        $updated=Get-Content -LiteralPath $lock -Raw | ConvertFrom-Json
        $dep=@($updated.packages | Where-Object slug -EQ 'hwp_reg_dependency')
        if ($dep.Count -ne 1 -or $dep[0].sha256 -ne $hash2 -or $dep[0].version -ne '2.0.0' -or !(GetEmbeddedArchive $packed ('herdwp-packages/'+$hash2+'.zip') $hash2)) { throw 'Updated lock or archive is incorrect.' }; $completed+=$phase
        $phase='backup'; $i=CheckSite $b
        $longRel=$null
        if (Test-Path -LiteralPath (Join-Path $directory 'long-paths.cs') -PathType Leaf) {
            InitializeLongPaths
            $longDir='wp-content\upgrade\'+(('wordpress-7.2-latest-'+('a'*58))+'\')*3
            $longRel=$longDir+'asset with spaces & unicode.txt'
            $longPath=$i.path+'\'+$longRel
            [HerdWPFiles]::EnsureDirectory($i.path+'\'+$longDir.TrimEnd('\'))
            [HerdWPFiles]::WriteNewText($longPath,$id)
            if ($longPath.Length -le 260) { throw 'Regression fixture is not a long path.' }
            $longHash=[HerdWPFiles]::HashFile($longPath)
        }
        WP option update herdwp_regression_marker $id "--path=$($i.path)" --skip-plugins --skip-themes
        InvokeHerdChild @('backup',$b,'-Compress') $runner $private
        $backup=@(Get-ChildItem -LiteralPath $cfg.backupDirectory -Directory | Where-Object Name -Like ($b+'-*'))
        if ($backup.Count -ne 1 -or !(Test-Path -LiteralPath (Join-Path $backup[0].FullName 'files.zip'))) { throw 'Expected one compressed backup.' }; $completed+=$phase
        $phase='restore'; InvokeHerdChild @('restore',$backup[0].FullName,$d,'-NoOpen') $runner $private
        $null=AssertRegressionSite $d $coreVersion '1.0.0'; $i=CheckSite $d
        if ($longRel -and [HerdWPFiles]::HashFile($i.path+'\'+$longRel) -ne $longHash) { throw 'Long-path restored asset mismatch.' }
        if ((WPValue option get herdwp_regression_marker "--path=$($i.path)" --skip-plugins --skip-themes) -ne $id) { throw 'Restored database marker mismatch.' }; $completed+=$phase
        $phase='clone'; InvokeHerdChild @('clone',$d,$e,'-NoOpen') $runner $private
        $null=AssertRegressionSite $e $coreVersion '1.0.0'; $i=CheckSite $e
        if ($longRel -and [HerdWPFiles]::HashFile($i.path+'\'+$longRel) -ne $longHash) { throw 'Long-path cloned asset mismatch.' }
        if ((WPValue option get herdwp_regression_marker "--path=$($i.path)" --skip-plugins --skip-themes) -ne $id) { throw 'Cloned database marker mismatch.' }; $completed+=$phase
        $phase='reset'; InvokeHerdChild @('reset',$e,'-Yes','-NoOpen') $runner $private
        $null=AssertRegressionSite $e $coreVersion '1.0.0' $false; $completed+=$phase
        $phase='listing'; InvokeHerdChild @('backups') $runner $private; $completed+=$phase
        $phase='prune-preview'; InvokeHerdChild @('prune',$b,'-Preview','-Yes') $runner $private
        if (!(Test-Path -LiteralPath $backup[0].FullName)) { throw 'Prune preview removed a backup.' }; $completed+=$phase
        $phase='vault'; InvokeHerdChild @('vault') $runner $private; $completed+=$phase
        $phase='cache-preview'; InvokeHerdChild @('cache','prune','-Preview') $runner $private; $completed+=$phase
        $phase='cache-prune'; InvokeHerdChild @('cache','prune','-Yes') $runner $private
        if (!(Test-Path -LiteralPath (Join-Path $cfg.packageVaultDirectory ($hash2+'.zip')) -PathType Leaf)) { throw 'Cache prune removed vault archive.' }; $completed+=$phase
        $phase='cleanup'
        if (Test-Path -LiteralPath (Join-Path $directory 'bulk-cleanup.ps1') -PathType Leaf) {
            InvokeHerdChild @('cleanup','-Sites',($sites -join ','),'-Purge','-Preview') $runner $private
            foreach ($name in $sites) { if (!(Test-Path -LiteralPath (Join-Path $root $name))) { throw 'Bulk preview deleted a site.' } }
            InvokeHerdChild @('cleanup','-Sites',($sites -join ','),'-Purge','-Yes') $runner $private
        } else { foreach ($name in $sites) { InvokeHerdChild @('delete',$name,'-Purge','-Yes') $runner $private } }
        foreach ($name in $sites) { if (Test-Path -LiteralPath (Join-Path $root $name)) { throw 'Test site was not deleted.' } }; $completed+=$phase
        $phase='complete'
    } catch { $status='failed'; ShowText "Live regression failed at $phase. Inspect sites $($sites -join ', ') and private test directory $work. $($_.Exception.Message)" -ForegroundColor Red }
    finally {
        # Never delete the work directory on failure: its backups aid recovery. Remove credential copy either way.
        if (Test-Path -LiteralPath $private) { Remove-Item -LiteralPath $private -Force }
        if ($status -eq 'passed') { RemoveSafeTree $work }
    }
    [pscustomobject]@{release=$label;test='live-project-and-management';status=$status;phase=$phase;sites=$sites;completed=$completed;workDirectory=$(if ($status -eq 'failed') {$work} else {$null})}
}
function RunRegression {
    if ($Report) { AssertNewReportPath $Report }
    $results=@(); $directories=@(); if ($Against) { $directories+=@([pscustomobject]@{path=(SettingPath $Against (Get-Location).Path);label='baseline'}) }; $directories+=@([pscustomobject]@{path=$PSScriptRoot;label='candidate'})
    foreach ($release in $directories) {
        try { $results+=@(RunFixtureSuite $release.path $release.label) } catch { ShowText "Fixture runner failed for $($release.label): $($_.Exception.Message)" -ForegroundColor Red; $results+=[pscustomobject]@{release=$release.label;test='fixture-runner';status='failed';phase='parse-or-discovery'} }
        if ($Full -and !(@($results | Where-Object { $_.release -eq $release.label -and $_.status -eq 'failed' }).Count)) {
            try { $results+=@(RunLiveRegression $release.path $release.label) } catch { ShowText "Live runner failed for $($release.label): $($_.Exception.Message)" -ForegroundColor Red; $results+=[pscustomobject]@{release=$release.label;test='live-runner';status='failed';phase='setup-or-cleanup'} }
        }
    }
    if ($UpgradeConfig -and $results.status -notcontains 'failed') {
        try { UpgradeConfigFile $Config; $results+=[pscustomobject]@{release='candidate';test='config-upgrade';status='passed'} } catch { ShowText "Config upgrade failed: $($_.Exception.Message)" -ForegroundColor Red; $results+=[pscustomobject]@{release='candidate';test='config-upgrade';status='failed'} }
    }
    $results | Format-Table -AutoSize | Out-Host
    $overall=if ($results.status -contains 'failed') {'failed'} else {'passed'}
    if ($Report) { SaveTestReport $Report @{format=1;kind='regression';status=$overall;results=$results} }
    if ($overall -eq 'failed') { throw 'Regression checks or requested configuration upgrade failed.' }
    ShowText 'Regression checks passed.' -ForegroundColor Green
}
