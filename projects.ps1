# Portable project manifests. No database dumps, wp-config or download URLs.
function UseSitePHP([string]$path,[string]$version) {
    Push-Location -LiteralPath $path
    try {
        if ($version) {
            if ($version -notmatch '^\d+\.\d+$') { throw 'PHP version must be major.minor.' }
            $bin=Join-Path $env:USERPROFILE ('.config\herd\bin\php'+$version.Replace('.','')+'\php.exe')
            if (!(Test-Path -LiteralPath $bin -PathType Leaf)) { throw "Install PHP $version in Herd first." }
            & herd isolate $version | ShowNative; CheckExit 'Herd PHP isolation failed'
        }
        $bin=(& herd which-php | Select-Object -Last 1).Trim(); CheckExit 'Cannot resolve site PHP'
        if (!(Test-Path -LiteralPath $bin -PathType Leaf)) { throw 'Herd did not return a valid PHP executable.' }
        $actual=(& $bin -r 'echo PHP_MAJOR_VERSION, chr(46), PHP_MINOR_VERSION;') -join ''; CheckExit 'Cannot read site PHP version'
        if ($version -and $actual -ne $version) { throw 'Isolated PHP version mismatch.' }
        $script:php=$bin
    } finally { Pop-Location }
}
function ProjectPackagePath($p) {
    if ($p.kind -notin @('plugin','theme') -or $p.slug -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_.-]*$' -or $p.slug -match '\.$' -or $p.slug -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)') { throw 'Invalid package identity.' }
    if ($p.kind -eq 'theme') { return "themes/$($p.slug)" }
    return "plugins/$($p.slug)"
}
function ProjectZip($p) {
    if ($p.slug -notmatch '^[a-z0-9-]+$' -or $p.version -notmatch '^[a-zA-Z0-9][a-zA-Z0-9._-]*$') { throw 'Package cannot be resolved to official release.' }
    $folder=if ($p.kind -eq 'plugin') {'plugin'} else {'theme'}
    $url="https://downloads.wordpress.org/$folder/$($p.slug).$($p.version).zip"
    return GetPackage ([pscustomobject]@{Kind=$p.kind;Source='url';Value=$url})
}
function FileDigest($stream) { $sha=[Security.Cryptography.SHA256]::Create(); try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() } }
function TestArchivePackage($p,$path,$zip) {
    if (!(Test-Path -LiteralPath $path -PathType Container)) { return $null }
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $path=[IO.Path]::GetFullPath($path).TrimEnd('\','/')
        $a=[IO.Compression.ZipFile]::OpenRead($zip)
        try {
            $files=@(Get-ChildItem -LiteralPath $path -Recurse -Force -File)
            $entries=@($a.Entries | Where-Object { !$_.FullName.Replace('\','/').EndsWith('/') })
            if ($files.Count -ne $entries.Count) { return $null }
            $map=@{}; foreach ($e in $entries) {  $entryName=$e.FullName.Replace('\','/'); if (!$entryName.StartsWith($p.slug+'/',[StringComparison]::Ordinal)) { return $null }; $rel=$entryName.Substring($p.slug.Length+1); if ($map.ContainsKey($rel)) { return $null }; $map[$rel]=$e }
            foreach ($f in $files) {
                $rel=$f.FullName.Substring($path.Length+1).Replace('\','/'); if (!$map.ContainsKey($rel)) { return $null }
                $s=$map[$rel].Open(); try { $digest=FileDigest $s } finally { $s.Dispose() }
                if ($digest -ne (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash) { return $null }
            }
            return (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
        } finally { $a.Dispose() }
    } catch { Write-Verbose (MaskText ("Archive comparison failed: " + $_.Exception.Message)); return $null }
}
function TestOfficialPackage($p,$path) {
    try { return TestArchivePackage $p $path (ProjectZip $p) } catch { return $null }
}
function FindCachedPackage($p,$path) {
    foreach ($folder in @($script:packageVault,$script:packageRoot)) {
        if (!$folder -or !(Test-Path -LiteralPath $folder -PathType Container)) { continue }
        foreach ($zip in Get-ChildItem -LiteralPath $folder -File -Filter '*.zip') {
            if ($zip.BaseName -notmatch '^[a-fA-F0-9]{64}$') { continue }
            AssertTree $zip.FullName
            $hash=TestArchivePackage $p $path $zip.FullName
            if ($hash) { $null=SavePackageArchive $zip.FullName; return $hash }
        }
    }
    return $null
}
function SavePackageArchive($zip) {
    AssertTree $zip
    AssertCacheLocation $script:packageVault
    $hash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    New-Item -ItemType Directory -Path $script:packageVault -Force | Out-Null
    $dest=Join-Path $script:packageVault "$hash.zip"
    if (!(Test-Path -LiteralPath $dest)) {
        $tmp=Join-Path $script:packageVault ('.pin-'+[guid]::NewGuid().ToString('N')+'.tmp')
        try {
            Copy-Item -LiteralPath $zip -Destination $tmp
            if ((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $hash) { throw 'Package changed during caching.' }
            Move-Item -LiteralPath $tmp -Destination $dest
        } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
    }
    AssertTree $dest
    if ((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $hash) { throw 'Private package archive hash mismatch.' }
    return $dest
}
function ResolvePrivatePackage($p) {
    if ($p.sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'Package hash required.' }
    AssertCacheLocation $script:packageVault
    $zip=Join-Path $script:packageVault ($p.sha256.ToLowerInvariant()+'.zip')
    if (!(Test-Path -LiteralPath $zip -PathType Leaf)) {
        foreach ($candidate in @(Get-ChildItem -LiteralPath $script:packageRoot -File -Filter '*.zip' -ErrorAction SilentlyContinue)) {
            AssertTree $candidate.FullName
            if ((Get-FileHash -LiteralPath $candidate.FullName -Algorithm SHA256).Hash -eq $p.sha256) { $zip=SavePackageArchive $candidate.FullName; break }
        }
    }
    if (!(Test-Path -LiteralPath $zip -PathType Leaf)) { throw "Pinned private package missing: $($p.kind):$($p.slug). Import its exact ZIP with herdwp cache import <zip>, or warm the matching bundle." }
    AssertTree $zip
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $p.sha256) { throw 'Pinned private package archive hash mismatch.' }
    return $zip
}
function PrepareBundlePackages($packages) {
    $seen=@{}; $result=@()
    foreach ($package in $packages) {
        $key="$($package.Kind)|$($package.Source)|$($package.Value)"
        if (!$seen.ContainsKey($key)) {
            $zip=GetPackage $package
            $seen[$key]=SavePackageArchive $zip
        }
        $result+= [pscustomobject]@{Kind=$package.Kind;Source=$package.Source;Value=$package.Value;LocalZip=$seen[$key]}
    }
    return $result
}
function PackProject($name,$destination) {
    if (!$destination) { throw 'Usage: herdwp pack <site> <project-directory> [-VendorPackages]' }
    $i=CheckSite $name; UseSitePHP $i.path ''; AssertTree (Join-Path $i.path 'wp-content')
    $dest=SettingPath $destination (Get-Location).Path
    $h=$root.TrimEnd('\','/'); if ($dest -eq $h -or $dest.StartsWith($h+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Project must be outside Herd root.' }
    $ancestor=$dest
    while ($ancestor) { if (Test-Path -LiteralPath $ancestor) { $a=Get-Item -LiteralPath $ancestor -Force; if (!$a.PSIsContainer -or ($a.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe project destination.' } }; $parent=Split-Path -Parent $ancestor; if ($parent -eq $ancestor) { break }; $ancestor=$parent }
    if (Test-Path -LiteralPath $dest) { AssertTree $dest }
    $mode=GetPackMode
    foreach ($managed in @($cacheRoot,$script:packageRoot,$script:packageVault,$script:backupRoot,$script:bundleRoot)) { if ($managed -and (TestPathOverlap $dest $managed)) { throw 'Project cannot overlap managed storage.' } }
    foreach ($mapping in @(LocalSourceMappings)) { if (TestPathOverlap $dest $mapping.Directory) { throw 'Project cannot overlap private repository.' } }
    foreach ($reserved in @('herdwp.lock.json','herdwp-packages','herdwp-core.zip')) { if (Test-Path -LiteralPath (Join-Path $dest $reserved)) { throw 'Project output already exists.' } }
    $manifest=Join-Path $dest 'herdwp.project.json'; $src=Join-Path $dest 'herdwp-source'
    if ((Test-Path -LiteralPath $manifest) -or (Test-Path -LiteralPath $src)) { throw 'Project output already exists. Pack to a new folder and review changes before replacing tracked files.' }
    $m=WPValue eval-file (Join-Path $PSScriptRoot 'project-inventory.php') --skip-plugins --skip-themes "--path=$($i.path)" | ConvertFrom-Json
    if ($m.format -ne 1) { throw 'Invalid inventory.' }
    $seen=@{}; $unknown=@(); $unapproved=@()
    foreach ($p in $m.packages) {
        $rel=ProjectPackagePath $p; if ($seen.ContainsKey($rel)) { throw 'Multiple plugin entry files in one package are not supported.' }; $seen[$rel]=$true
        $path=Join-Path (Join-Path $i.path 'wp-content') $rel
        $hash=$null; $approved=($IncludeSource -split ',' | ForEach-Object { $_.Trim() }) -contains "$($p.kind):$($p.slug)"; if (!$VendorPackages -and !$approved) { $hash=TestOfficialPackage $p $path }
        if ($hash) { $p | Add-Member NoteProperty source 'wordpress.org'; $p | Add-Member NoteProperty sha256 $hash }
        elseif (!$VendorPackages -and !$approved -and ($hash=FindCachedPackage $p $path)) { $p | Add-Member NoteProperty source 'private-cache'; $p | Add-Member NoteProperty sha256 $hash }
        else { $p | Add-Member NoteProperty source 'project'; $unknown+= $p; if (!$VendorPackages -and !$approved) { $unapproved+= $p } }
    }
    if ($unapproved.Count) {
        ShowText 'Unverified/custom packages (not automatically copied):'; foreach ($p in $unapproved) { ShowText "$($p.kind): $($p.slug)" }
        throw 'Review these packages and rerun with -IncludeSource "plugin:slug,theme:slug" or -VendorPackages. Check licences and secrets before Git.'
    }
    if (!$Yes -and $unknown.Count -and (Read-Host 'Copy installed source packages? Review licences and secrets before Git. Type VENDOR') -cne 'VENDOR') { return }
    foreach ($p in $unknown) {
        $from=Join-Path (Join-Path $i.path 'wp-content') (ProjectPackagePath $p)
        $items=@(Get-Item -LiteralPath $from -Force); if ($items[0].PSIsContainer) { $items+=@(GetSafeTree $from) }
        if ($items | Where-Object { $_.Name -eq '.git' -or $_.Name -eq '.env' -or $_.Name -like '.env.*' -or $_.Name -eq 'wp-config.php' -or $_.Name -like '*.pem' -or $_.Name -like '*.key' }) { throw 'Source contains Git metadata or potential secret files. Remove from a disposable copy before packing.' }
    }
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    foreach ($p in $unknown) {
        $rel=ProjectPackagePath $p; $from=Join-Path (Join-Path $i.path 'wp-content') $rel; $to=Join-Path $src $rel
        New-Item -ItemType Directory -Path (Split-Path -Parent $to) -Force | Out-Null
        if (Test-Path -LiteralPath $from -PathType Container) { CopySafeTree $from $to } else { Copy-Item -LiteralPath $from -Destination $to -Force }
    }
    CompleteProjectPack $m $dest $mode
    WriteProjectJson $manifest $m
    ShowText "Project packed: $dest" -ForegroundColor Green
    ShowText "Pack mode: $mode. No DB dump, wp-config, media, MU plugins or custom root files exported. Review source and archive licences before committing."
}
function ReadProject($source) {
    $project=SettingPath $source (Get-Location).Path; AssertTree $project
    $m=Get-Content -LiteralPath (Join-Path $project 'herdwp.project.json') -Raw | ConvertFrom-Json
    $mode=GetUnpackMode
    $lockPath=Join-Path $project 'herdwp.lock.json'
    if ($mode -ne 'latest' -and (Test-Path -LiteralPath $lockPath)) { $m=Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json }
    $script:projectCoreZip=$null
    if ($m.coreSha256 -and !$WordPressVersion -and !$WordPressLocale) { $script:projectCoreZip=GetEmbeddedArchive $project 'herdwp-core.zip' $m.coreSha256; if (!$script:projectCoreZip) { throw 'Portable core archive missing.' } }
    if ($m.format -ne 1 -or (!(TestCoreVersion $m.wordpress.version) -and $m.wordpress.version -notin @('latest','beta','rc')) -or $m.wordpress.locale -notmatch '^[a-zA-Z0-9_]+$' -or $m.php -notmatch '^\d+\.\d+$' -or $m.database.tablePrefix -notmatch '^[a-zA-Z0-9_]+$') { throw 'Invalid project manifest.' }
    $seen=@{}; $activeThemes=0; $themeCount=0
    foreach ($p in $m.packages) {
        $rel=ProjectPackagePath $p; if ($seen.ContainsKey($rel)) { throw 'Duplicate project package.' }; $seen[$rel]=$true
        if ($p.kind -eq 'plugin' -and ($p.entry -notmatch '^[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*\.php$' -or $p.entry -match '(^|/)\.\.?(/|$)' -or !($p.entry -eq $p.slug -or $p.entry.StartsWith($p.slug+'/')))) { throw 'Invalid plugin entry.' }
        if ($p.kind -eq 'theme') { $themeCount++; if ($p.active) { $activeThemes++ } }
        if ($p.source -eq 'project') { $path=ProjectSourcePath $project $p; AssertProjectSource $path $p }
        elseif ($p.source -in @('wordpress.org','private-cache')) { $p | Add-Member NoteProperty localZip (ResolveProjectArchive $project $p $mode) -Force }
        else { throw 'Unknown project package source.' }
    }
    if ($themeCount -gt 0 -and $activeThemes -ne 1) { throw 'Project with installed themes requires exactly one active theme.' }
    $script:projectFolder=$project
    return $m
}
function InstallProject($m) {
    if (@($m.packages | Where-Object { $_.kind -eq 'theme' }).Count -eq 0) {
        ShowText 'Project has no installed themes; preserving theme-free environment. The frontend may not render until a theme is installed.'
    }
    foreach ($p in $m.packages) {
        $rel=ProjectPackagePath $p
        if ($p.source -eq 'project') {
            $from=ProjectSourcePath $script:projectFolder $p; $to=Join-Path (Join-Path $dir 'wp-content') $rel
            if (Test-Path -LiteralPath $to) { throw 'Project destination package already exists.' }
            New-Item -ItemType Directory -Path (Split-Path -Parent $to) -Force | Out-Null
            CopyProjectSource $from $to $p
        } else { WP $p.kind install $p.localZip --skip-plugins --skip-themes }
    }
    foreach ($p in $m.packages) { if ($p.kind -eq 'theme' -and $p.active) { WP theme activate $p.slug --skip-plugins --skip-themes } }
    foreach ($p in $m.packages) { if ($p.kind -eq 'plugin' -and $p.active) { WP plugin activate $p.entry --skip-plugins --skip-themes } }
}
