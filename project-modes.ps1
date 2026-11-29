# Project policy and archive resolution. The legacy manifest remains readable.
function WriteProjectJson($path,$value) {
    [IO.File]::WriteAllText($path,($value | ConvertTo-Json -Depth 20),(New-Object System.Text.UTF8Encoding($false)))
}
function GetPackMode {
    $flags=@(@($ManifestOnly,$IncludeArchives,$Portable) | Where-Object { $_ })
    if ($flags.Count -gt 1) { throw 'Choose one packing mode.' }
    $mode=if ($ManifestOnly) {'manifest'} elseif ($IncludeArchives) {'archives'} elseif ($Portable) {'portable'} elseif ($c.projects.defaultPackMode) {$c.projects.defaultPackMode} else {'manifest'}
    if ($mode -notin @('manifest','archives','portable')) { throw 'Invalid defaultPackMode.' }; return $mode
}
function GetUnpackMode {
    $flags=@(@($Locked,$Flexible,$Latest) | Where-Object { $_ })
    if ($flags.Count -gt 1) { throw 'Choose one unpacking mode.' }
    $mode=if ($Locked) {'locked'} elseif ($Flexible) {'flexible'} elseif ($Latest) {'latest'} elseif ($c.projects.defaultUnpackMode) {$c.projects.defaultUnpackMode} else {'locked'}
    if ($mode -notin @('locked','flexible','latest')) { throw 'Invalid defaultUnpackMode.' }; return $mode
}
function TestCoreVersion($v) { return ([string]$v -match '^\d+\.\d+(?:\.\d+)?(?:-(?:beta|RC)\d+)?$') }
function AssertCoreVersion($folder,$version) {
    $f=Join-Path $folder 'wp-includes/version.php'
    $text=Get-Content -LiteralPath $f -Raw
    if ($text -notmatch ('\$wp_version\s*=\s*[''\"]'+[regex]::Escape($version)+'[''\"]\s*;')) { throw 'Core version does not match requested version.' }
}
function GetEmbeddedArchive($project,$relative,$hash) {
    if ($hash -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid embedded archive hash.' }
    $path=Join-Path $project $relative
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    AssertTree $path
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $hash) { throw 'Embedded archive hash mismatch.' }
    return $path
}
function CompleteProjectPack($m,$dest,$mode) {
    if ($mode -ne 'manifest' -and !$Yes) {
        if ((Read-Host 'Include dependency ZIPs? Check licences and private repository access. Type ARCHIVES') -cne 'ARCHIVES') { throw 'Archive inclusion cancelled.' }
    }
    if ($mode -ne 'manifest') {
        foreach ($p in $m.packages) {
            if ($p.source -eq 'project' -or ($mode -eq 'archives' -and $p.source -ne 'private-cache')) { continue }
            $zip=if ($p.source -eq 'private-cache') { ResolvePrivatePackage $p } else { ProjectZip $p }
            if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $p.sha256) { throw 'Archive changed during packing.' }
            $folder=Join-Path $dest 'herdwp-packages'; New-Item -ItemType Directory -Path $folder -Force | Out-Null
            Copy-Item -LiteralPath $zip -Destination (Join-Path $folder ($p.sha256+'.zip')) -Force
            $null=GetEmbeddedArchive $dest ('herdwp-packages/'+$p.sha256+'.zip') $p.sha256
        }
    }
    if ($mode -eq 'portable') {
        $core=GetCore $m.wordpress.version $m.wordpress.locale $cacheRoot
        AssertTree $core; AssertCoreVersion $core $m.wordpress.version
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip=Join-Path $dest 'herdwp-core.zip'
        [IO.Compression.ZipFile]::CreateFromDirectory($core,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
        $m | Add-Member NoteProperty coreSha256 ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()) -Force
    }
    WriteProjectJson (Join-Path $dest 'herdwp.lock.json') $m
    if ($c.projects.generateGitignore -ne $false -and !(Test-Path -LiteralPath (Join-Path $dest '.gitignore'))) {
        [IO.File]::WriteAllText((Join-Path $dest '.gitignore'),".env`n.env.*`nherdwp.conf.json`nwp-config.php`n*.sql`n*.log`n")
    }
}
function RestoreProjectCore($zip,$cached,$version) {
    # Extract to independent staging; never overwrite a different existing cache.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $stage=Join-Path (Split-Path -Parent $cached) ('.p-'+[guid]::NewGuid().ToString('N').Substring(0,12))
    New-Item -ItemType Directory -Path $stage | Out-Null
    try {
        $hash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
        $target=Join-Path (Split-Path -Parent $cached) ($version+'-p'+$hash.Substring(0,16))
        ExpandCheckedCoreZip $zip $stage $target
        AssertCoreVersion $stage $version
        if (Test-Path -LiteralPath (Join-Path $stage 'wp-config.php')) { throw 'Portable core must not contain wp-config.php.' }
        # Short hash prefix keeps paths within legacy Windows limits. Full file comparison
        # below rejects any prefix collision or changed cache; never overwrite it.
        if (Test-Path -LiteralPath $target) { AssertTree $target; $existing=@(Get-ChildItem -LiteralPath $target -Recurse -Force -File); $incoming=@(Get-ChildItem -LiteralPath $stage -Recurse -Force -File); if ($existing.Count -ne $incoming.Count) { throw 'Portable core cache differs; remove it manually.' }; foreach ($f in $incoming) { $other=Join-Path $target ($f.FullName.Substring($stage.Length+1)); if (!(Test-Path -LiteralPath $other -PathType Leaf) -or (Get-FileHash -LiteralPath $other).Hash -ne (Get-FileHash -LiteralPath $f.FullName).Hash) { throw 'Portable core cache differs; remove it manually.' } } }
        else { Move-Item -LiteralPath $stage -Destination $target }
        return $target
    } finally { if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force } }
}
function ResolveExactProjectArchive($project,$p) {
    if ($p.sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'Package hash required.' }
    $zip=GetEmbeddedArchive $project ('herdwp-packages/'+$p.sha256+'.zip') $p.sha256
    if ($zip) { return $zip }
    # All archives may have been pinned during installation, including official ones.
    $zip=Join-Path $script:packageVault ($p.sha256.ToLowerInvariant()+'.zip')
    if (Test-Path -LiteralPath $zip -PathType Leaf) { return ResolvePrivatePackage $p }
    if ($p.source -eq 'private-cache') {
        foreach ($candidate in @(Get-ChildItem -LiteralPath $script:packageRoot -File -Filter '*.zip' -ErrorAction SilentlyContinue)) { AssertTree $candidate.FullName; if ((Get-FileHash -LiteralPath $candidate.FullName).Hash -eq $p.sha256) { return SavePackageArchive $candidate.FullName } }
        foreach ($m in @(LocalSourceMappings)) {
            if (!(Test-Path -LiteralPath $m.Directory -PathType Container)) { continue }
            foreach ($f in Get-ChildItem -LiteralPath $m.Directory -File -Filter '*.zip' -Recurse) { AssertLocalPath $f.FullName; if ((Get-FileHash -LiteralPath $f.FullName).Hash -eq $p.sha256) { return SavePackageArchive $f.FullName } }
        }
        return ResolvePrivatePackage $p
    }
    $zip=ProjectZip $p
    if ((Get-FileHash -LiteralPath $zip).Hash -ne $p.sha256) { throw 'Pinned package archive hash mismatch.' }
    return SavePackageArchive $zip
}
function ReadPackageVersion($p,$zip) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $entry=if ($p.kind -eq 'theme') { "$($p.slug)/style.css" } else { $p.entry }
    $a=[IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $found=@($a.Entries | Where-Object { $_.FullName.Replace('\','/') -ceq $entry })
        if ($found.Count -ne 1) { throw 'Replacement archive does not contain expected package entry.' }
        $reader=New-Object IO.StreamReader -ArgumentList ($found[0].Open())
        try { $buf=New-Object char[] 8192; $n=$reader.ReadBlock($buf,0,$buf.Length); $txt=-join $buf[0..([Math]::Max(0,$n-1))] } finally { $reader.Dispose() }
        if ($txt -notmatch '(?im)^\s*(?:[/*#]+\s*)?Version:\s*([^\r\n]+)') { throw 'Replacement version header missing.' }
        $v=$Matches[1].Trim().TrimEnd('*','/',' '); if ($v -notmatch '^[a-zA-Z0-9][a-zA-Z0-9._+-]*$') { throw 'Invalid replacement version.' }; return $v
    } finally { $a.Dispose() }
}
function ResolveLatestProjectArchive($p) {
    if ($OfflinePackages) { throw 'Current dependency resolution requires online package mode; use locked for offline reconstruction.' }
    if ($p.source -eq 'wordpress.org') { return SavePackageArchive (GetPackage ([pscustomobject]@{Kind=$p.kind;Source='wp';Value=$p.slug})) }
    $key="$($p.kind):$($p.slug)"; $mapping=if ($c.projects.privatePackages) { $c.projects.privatePackages.PSObject.Properties[$key] } else { $null }
    if (!$mapping -or !$mapping.Value) { throw "No private replacement mapping for $key. Configure projects.privatePackages." }
    $value=[string]$mapping.Value
    if ($value.StartsWith('https://')) { $RefreshPackages=$true; return SavePackageArchive (GetPackage ([pscustomobject]@{Kind=$p.kind;Source='url';Value=$value})) }
    $path=SettingPath $value $base; AssertLocalPath $path; return SavePackageArchive $path
}
function ResolveProjectArchive($project,$p,$mode) {
    if ($mode -ne 'latest') {
        try { return ResolveExactProjectArchive $project $p } catch {
            # Integrity failures must not become silent substitutions.
            if ($mode -ne 'flexible' -or $_.Exception.Message -notmatch 'missing|not cached|download failed|Cannot resolve') { throw }
            ShowWarning "Exact package unavailable: $($p.slug); trying current release."
        }
    }
    $zip=ResolveLatestProjectArchive $p; $version=ReadPackageVersion $p $zip
    if ($mode -eq 'flexible') {
        $old=$null; $new=$null
        if (![version]::TryParse([string]$p.version,[ref]$old) -or ![version]::TryParse([string]$version,[ref]$new) -or $new -lt $old) { throw 'Cannot prove replacement is same or newer; use -Latest explicitly.' }
    }
    ShowWarning "Dependency $($p.slug): $($p.version) -> $version (not locked reconstruction)."
    return $zip
}
function ProjectSourcePath($project,$p) {
    if (!$p.sourcePath) { return Join-Path (Join-Path $project 'herdwp-source') (ProjectPackagePath $p) }
    $rel=[string]$p.sourcePath
    if ($rel -ne '.' -and ($rel -notmatch '^[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*$' -or $rel -match '(^|/)\.\.?(/|$)')) { throw 'Unsafe sourcePath.' }
    return Join-Path $project $rel
}
function AssertProjectSource($path,$p) {
    AssertLocalPath $path
    if (!$p.sourcePath) { AssertTree $path; return }
    if (!@($p.sourceFiles).Count -or !$p.sourceFiles) { throw 'Explicit sourcePath requires sourceFiles allowlist.' }
    foreach ($rel in $p.sourceFiles) {
        if ($rel -notmatch '^[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*$' -or $rel -match '(^|/)(?:\.|\.\.|\.git|\.env(?:\.[^/]*)?|wp-config\.php|herdwp[^/]*\.json)(/|$)') { throw 'Unsafe sourceFiles entry.' }
        $f=Join-Path $path $rel; AssertLocalPath $f; AssertTree $f
        $items=@(Get-Item -LiteralPath $f -Force); if ($items[0].PSIsContainer) { $items+=@(GetSafeTree $f) }
        if ($items | Where-Object { $_.Name -match '^(\.git|\.env(?:\..*)?|wp-config\.php|herdwp.*\.json)$|\.(pem|key|sql)$' }) { throw 'Potential secrets or Git metadata in sourceFiles.' }
    }
}
function CopyProjectSource($from,$to,$p) {
    if (!$p.sourcePath) { if (Test-Path -LiteralPath $from -PathType Container) { CopySafeTree $from $to } else { Copy-Item -LiteralPath $from -Destination $to -Force }; return }
    AssertProjectSource $from $p
    New-Item -ItemType Directory -Path $to | Out-Null
    foreach ($rel in $p.sourceFiles) { $dest=Join-Path $to $rel; New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null; if (Test-Path -LiteralPath (Join-Path $from $rel) -PathType Container) { CopySafeTree (Join-Path $from $rel) $dest } else { Copy-Item -LiteralPath (Join-Path $from $rel) -Destination $dest -Force } }
}
function ShowVault {
    AssertCacheLocation $script:packageVault
    $bad=0; $count=0
    foreach ($f in @(Get-ChildItem -LiteralPath $script:packageVault -File -Filter '*.zip' -ErrorAction SilentlyContinue)) {
        AssertTree $f.FullName; $count++; $ok=(Get-FileHash -LiteralPath $f.FullName).Hash -eq $f.BaseName
        if (!$ok) { $bad++ }; ShowText "$($f.Name) | $($f.Length) bytes | $(if ($ok) {'OK'} else {'INVALID'})"
    }
    ShowText "$count archives; $bad invalid. Vault is not removed by cache prune."
    if ($bad) { throw 'Vault integrity check failed.' }
}

function ExpandCheckedCoreZip($zip,$stage,$finalRoot) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
        $a=[IO.Compression.ZipFile]::OpenRead($zip)
        try {
            $seen=@{}; foreach ($e in $a.Entries) {
                $n=$e.FullName.Replace('\','/'); $parts=$n.TrimEnd('/').Split('/')
                foreach ($part in $parts) { if (!$part -or $part -in @('.','..') -or $part -match '[:<>"|?*\x00-\x1f]|[. ]$' -or $part -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)') { throw 'Unsafe core ZIP path.' } }
                if ($seen.ContainsKey($n.TrimEnd('/'))) { throw 'Duplicate core ZIP entry.' }; $seen[$n.TrimEnd('/')]=$true
                $to=Join-Path $stage $n
                # Windows PowerShell 5.1 / .NET Framework may still enforce MAX_PATH.
                foreach ($root in @($stage,$finalRoot)) {
                    if (!$root) { continue }
                    $full=$root.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar+$n.Replace('/',[string][IO.Path]::DirectorySeparatorChar)
                    $parent=if ($n.EndsWith('/')) { $full.TrimEnd('\','/') } else { $full.Substring(0,$full.LastIndexOf([IO.Path]::DirectorySeparatorChar)) }
                    if ($full.Length -ge 260 -or $parent.Length -ge 248) { throw 'Core archive path exceeds legacy Windows limits. Set cacheDirectory to a shorter absolute path (for example C:\HWP\core) and retry.' }
                }
                if ($n.EndsWith('/')) { New-Item -ItemType Directory -Path $to -Force | Out-Null }
                else { New-Item -ItemType Directory -Path (Split-Path -Parent $to) -Force | Out-Null; [IO.Compression.ZipFileExtensions]::ExtractToFile($e,$to,$false) }
            }
        } finally { $a.Dispose() }
}

function FindPrerelease($channel) {
    $page=Invoke-WebRequest -UseBasicParsing -Uri 'https://wordpress.org/download/releases/' -TimeoutSec 30
    $type=if ($channel -eq 'beta') {'beta'} else {'RC'}
    $pattern='https://wordpress\.org/wordpress-(\d+\.\d+(?:\.\d+)?-'+$type+'\d+)\.zip(?:["''?#]|$)'
    $versions=@([regex]::Matches($page.Content,$pattern,[Text.RegularExpressions.RegexOptions]::IgnoreCase) | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if (!$versions.Count) { throw 'No published prereleases found; specify exact version.' }
    return ($versions | Sort-Object @{Expression={[version](($_ -split '-')[0])};Descending=$true},@{Expression={[int]([regex]::Match($_,'\d+$').Value)};Descending=$true} | Select-Object -First 1)
}
function DownloadPrerelease($version,$stage) {
    $url="https://wordpress.org/wordpress-$version.zip"
    $zip=Join-Path $stage 'release.zip'; $unpacked=Join-Path $stage 'release'
    $raw=(Invoke-WebRequest -UseBasicParsing -Uri ($url+'.md5') -TimeoutSec 30).Content
    $expected=if ($raw -is [byte[]]) {[Text.Encoding]::ASCII.GetString($raw).Trim()} else {([string]$raw).Trim()}
    if ($expected -notmatch '^[a-fA-F0-9]{32}$') { throw 'Official prerelease checksum unavailable.' }
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip -TimeoutSec 180
    if ((Get-FileHash -LiteralPath $zip -Algorithm MD5).Hash -ne $expected) { throw 'Official prerelease checksum mismatch.' }
    New-Item -ItemType Directory -Path $unpacked | Out-Null
    ExpandCheckedCoreZip $zip $unpacked
    $source=Join-Path $unpacked 'wordpress'; AssertCoreVersion $source $version
    foreach ($folder in @('plugins','themes')) {
        $content=Join-Path $source ('wp-content/'+$folder)
        if (Test-Path -LiteralPath $content) { Get-ChildItem -LiteralPath $content -Force | Where-Object Name -ne 'index.php' | Remove-Item -Recurse -Force }
    }
    Get-ChildItem -LiteralPath $source -Force | Move-Item -Destination $stage
    Remove-Item -LiteralPath $unpacked -Recurse -Force; Remove-Item -LiteralPath $zip -Force
    AssertCoreVersion $stage $version
}
function UpdateProjectLock($source) {
    $project=SettingPath $source (Get-Location).Path; AssertTree $project
    foreach ($managed in @($cacheRoot,$script:packageRoot,$script:packageVault,$script:backupRoot,$script:bundleRoot,(SettingPath $c.herdRoot $base))) { if ($managed -and (TestPathOverlap $project $managed)) { throw 'Project cannot overlap managed storage.' } }
    foreach ($mapping in @(LocalSourceMappings)) { if (TestPathOverlap $project $mapping.Directory) { throw 'Project cannot overlap private repository.' } }
    $manifest=Join-Path $project 'herdwp.project.json'; $lock=Join-Path $project 'herdwp.lock.json'
    $m=Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($m.format -ne 1) { throw 'Invalid project manifest.' }
    # Use current lock for existing references, desired project for package membership and source files.
    $old=if (Test-Path -LiteralPath $lock) { Get-Content -LiteralPath $lock -Raw | ConvertFrom-Json } else { $m }
    if ($m.wordpress.version -eq 'latest') {
        if ($OfflineCore) { throw 'Locking latest core requires online core mode.' }
        $locale=[string]$m.wordpress.locale
        if ($locale -notmatch '^[a-zA-Z0-9_]+$') { throw 'Invalid locale.' }
        $response=Invoke-RestMethod -Uri "https://api.wordpress.org/core/version-check/1.7/?version=0.0&locale=$locale" -TimeoutSec 30
        $offer=$response.offers | Where-Object { $_.response -eq 'upgrade' -and $_.locale -eq $locale } | Select-Object -First 1
        if (!$offer -or !(TestCoreVersion $offer.current)) { throw 'Cannot resolve stable core for lock.' }
        $m.wordpress.version=[string]$offer.current
    } elseif ($m.wordpress.version -in @('beta','rc')) {
        if (!$AllowPrerelease -or $OfflineCore) { throw 'Locking a prerelease channel requires -AllowPrerelease and online core mode.' }
        $m.wordpress.version=FindPrerelease $m.wordpress.version
    }
    if (!(TestCoreVersion $m.wordpress.version)) { throw 'Invalid WordPress version.' }
    ShowText "WordPress lock: $($old.wordpress.version) -> $($m.wordpress.version)"
    if ($old.coreSha256 -and $m.wordpress.version -eq $old.wordpress.version -and $m.wordpress.locale -eq $old.wordpress.locale) { $m | Add-Member NoteProperty coreSha256 $old.coreSha256 -Force }
    elseif ($m.coreSha256) { $m.PSObject.Properties.Remove('coreSha256') }
    $copies=@(); $seen=@{}
    foreach ($p in $m.packages) {
        $rel=ProjectPackagePath $p; if ($seen.ContainsKey($rel)) { throw 'Duplicate project package.' }; $seen[$rel]=$true
        if ($p.source -eq 'project') { AssertProjectSource (ProjectSourcePath $project $p) $p; continue }
        if ($p.source -notin @('wordpress.org','private-cache')) { throw 'Unknown project package source.' }
        $prev=@($old.packages | Where-Object { $_.kind -eq $p.kind -and $_.slug -eq $p.slug }) | Select-Object -First 1
        $zip=ResolveLatestProjectArchive $p; $version=ReadPackageVersion $p $zip; $hash=(Get-FileHash -LiteralPath $zip).Hash.ToLowerInvariant()
        ShowText "$($p.slug): $($prev.version) -> $version"
        $p | Add-Member NoteProperty version $version -Force; $p | Add-Member NoteProperty sha256 $hash -Force
        if (($m.coreSha256 -or $p.source -eq 'private-cache') -and (Test-Path -LiteralPath (Join-Path $project 'herdwp-packages') -PathType Container)) { $copies+= [pscustomobject]@{Zip=$zip;Hash=$hash} }
    }
    if ($Preview) { ShowText 'Preview only: project and lock files unchanged (downloads may populate local cache/vault).'; return }
    if (!$Yes -and (Read-Host 'Update lock and any embedded dependency archives? Type UPDATE') -cne 'UPDATE') { return }
    foreach ($item in $copies) {
        $rel='herdwp-packages/'+$item.Hash+'.zip'; $existing=GetEmbeddedArchive $project $rel $item.Hash
        if (!$existing) { Copy-Item -LiteralPath $item.Zip -Destination (Join-Path $project $rel); $null=GetEmbeddedArchive $project $rel $item.Hash }
    }
    $temp=Join-Path $project ('.lock-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try { WriteProjectJson $temp $m; if (Test-Path -LiteralPath $lock) { $backup=$temp+'.previous'; [IO.File]::Replace($temp,$lock,$backup); Remove-Item -LiteralPath $backup -Force } else { Move-Item -LiteralPath $temp -Destination $lock }; ShowText 'Lock updated. Review Git diff before committing.' } finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force } }
}
