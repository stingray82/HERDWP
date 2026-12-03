[CmdletBinding(PositionalBinding=$false)]
param(
    [Parameter(Position=0)][string]$Site,
    [Parameter(Position=1)][string]$Bundle,
    [Parameter(Position=2)][string]$Target,
    [Alias("h","?")][switch]$Help,
    [Alias("v")][switch]$Version,
    [switch]$Check,
    [string]$Title,
    [switch]$Pick,
    [switch]$Login,
    [switch]$RefreshPackages,
    [switch]$OfflinePackages,
    [switch]$Yes,
    [switch]$All,
    [switch]$Orphaned,
    [switch]$Incomplete,
    [switch]$UnknownOwner,
    [switch]$Preview,
    [switch]$Purge,
    [string]$Sites,
    [switch]$Compress,
    [int]$Keep = -1,
    [string]$Config,
    [string]$WarmBundle,
    [string]$PhpVersion,
    [switch]$VendorPackages,
    [switch]$ManifestOnly,
    [switch]$IncludeArchives,
    [switch]$Portable,
    [switch]$Locked,
    [switch]$Flexible,
    [switch]$Latest,
    [string]$WordPressVersion,
    [string]$WordPressLocale,
    [switch]$AllowPrerelease,
    [string]$IncludeSource,
    [switch]$NoRedaction,
    [switch]$Redact,
    [switch]$NoOpen,
    [switch]$Finish,
    [switch]$Full,
    [switch]$UpgradeConfig,
    [switch]$Cleanup,
    [switch]$AllowProjectTests,
    [string]$Peer,
    [string]$Against,
    [string]$Report,
    [Alias("Offline")][switch]$OfflineCore
)

if ($Version -or $Site -eq 'version') { Write-Host ('HerdWP ' + (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'VERSION') -Raw).Trim()); return }
if ($Help -or $Site -in @('help','--help','/?')) {
    Write-Host @'
HerdWP v0.9.8 - WordPress development manager for Laravel Herd

INSTALLATION
  herdwp setup [-Config <path>]       Create private configuration
  herdwp --version                    Show version
  herdwp self-update -Check           Check managed release
  herdwp self-update                  Update managed installation
  herdwp self-update -AllowPrerelease  Opt in to preview releases (also with -Check)
  herdwp uninstall                    Remove managed application only

CREATE SITES
  herdwp                              Interactive management menu
  herdwp menu                         Interactive management menu
  herdwp ssl status | trust <site> | trust -All | remove <site>
  herdwp ssl check <source> -Peer <target>
  herdwp doctor                       Check local environment and DB connection
  herdwp cache                        List cached packages and core versions
  herdwp cache warm [bundle]           Cache and pin selected bundle (default if omitted)
  herdwp cache warm -All               Cache all bundles (explicit opt-in)
  herdwp cache import "<zip>"           Import exact ZIP into private archive store
  herdwp pack <site> "<directory>" -WarmBundle <bundle>  Warm bundle before matching
  herdwp cache prune -Preview         Preview cache removal
  herdwp cache prune                  Remove recognised cached entries
  herdwp reset <site>                  Backup then reset database (retain files)
  herdwp backup <site> -Compress       Compress website files in backup
  herdwp <site>                       Create with default bundle
  herdwp <site> <bundle>              Create with named bundle
  herdwp <site> -Pick                 Choose a bundle interactively
  herdwp <site> -Finish               Finish an existing installation

PROJECTS
  herdwp pack <site> "<directory>"      Capture project manifest
  herdwp pack <site> "<directory>" -IncludeSource "plugin:my-plugin,theme:my-theme"
  herdwp pack <site> "<directory>" -VendorPackages  Copy all packages
  herdwp unpack "<directory>" <site>    Rebuild project
  -ManifestOnly / -IncludeArchives / -Portable   Pack mode override
  -Locked / -Flexible / -Latest                  Unpack dependency mode
  -WordPressVersion <version>                    Override core (unpack/create)
  -WordPressLocale en_US                         Override core locale
  -AllowPrerelease                               Permit official beta/RC releases
  herdwp update "<project>" -Preview            Preview dependency lock changes
  herdwp update "<project>"                     Refresh dependency lock
  herdwp vault                                   List and verify pinned archives
  -PhpVersion 8.4                      Isolate new site PHP
  -Redact / -NoRedaction                Override output masking

DEVELOPMENT AND TESTING
  herdwp selftest                      Run all fixture suites (no config needed)
  herdwp selftest -Full                Live disposable regression + fixtures
  herdwp selftest -Full -Against "<release>" -UpgradeConfig -Report "<json>"
  herdwp config upgrade -Preview       Show missing optional settings
  herdwp config upgrade                Add missing settings with backup
  herdwp matrix "<project>" -Preview   Show compatibility cases
  herdwp validate "<project>"          Validate manifest and source paths (offline)
  herdwp test "<project>" -AllowPrerelease -AllowProjectTests -Report "<json>" -Cleanup
  herdwp sync "<project>" <site> -Preview / -Yes  Replace project packages only
  herdwp check "<project>" <site> -AllowProjectTests  Run existing-site checks
  herdwp info <site>                    Show local site inventory
  herdwp logs <site>                    Show last 80 debug log lines (may contain secrets)
  See AGENTS.md and herdwp.project.schema.json for manifest authoring.

MANAGE SITES
  herdwp list                         List local WordPress folders
  herdwp bundles                      List available bundles
  herdwp login <site>                 Open admin via local one-time login
  herdwp backup <site>                Back up files and database
  herdwp clone <site> <new-site>      Clone to a new site
  herdwp restore "<folder>" <new-site> Restore a backup to a new site
  herdwp delete <site>                Confirm, back up, and delete
  herdwp delete <site> -Yes           Skip confirmation (backup required)
  herdwp cleanup                      Select sites to delete (current database only)
  herdwp cleanup -Sites "one,two" -Preview  Preview named sites
  herdwp cleanup -All -Preview         Preview all eligible sites
  herdwp cleanup -Sites "one,two" -Purge -Yes  Delete and purge their backups

BACKUP MANAGEMENT
  herdwp backups                     List backups and disk usage
  herdwp backups <site>              List backups for a site
  herdwp backups -UnknownOwner       List backups without ownership metadata
  herdwp prune -UnknownOwner         Explicitly remove unknown-owner backups
  herdwp backups -Incomplete         List failed or interrupted backups
  herdwp prune -Incomplete -All -Preview  Preview incomplete backup removal
  herdwp prune -Incomplete           Select incomplete backups for removal
  herdwp backups -Orphaned           List backups with no site folder
  herdwp prune                       Select orphaned backups to remove
  herdwp prune -All                  Remove all orphaned backups
  herdwp prune <site>                Remove all backups for a site
  herdwp prune <site> -Pick          Select individual backups for a site
  herdwp prune <site> -Keep 2        Keep two newest backups
  herdwp prune -All -Preview         Preview without deleting
  herdwp restore                     Select backup and new site
  herdwp delete <site> -Purge         Delete site and its backups
  -Yes skips confirmation; -Preview for prune only.

INSTALLATION OPTIONS
  -Title "My Website"                 Set WordPress site title
  -Pick                               Choose a bundle interactively
  -Login                              Open admin with one-time login
  -NoOpen                             Do not launch browser after creation
  -Finish                             Complete an interrupted installation
  -OfflineCore                        Use cached WordPress core (-Offline alias)
  -OfflinePackages                    Use cached remote packages
  -RefreshPackages                    Force fresh package downloads
  -Config "C:\path\herdwp.conf.json"    Use alternative private configuration

EXAMPLES
  herdwp demo greenshift -Login
  herdwp demo -Pick -NoOpen
  herdwp demo -OfflineCore -OfflinePackages
  herdwp backup demo
  herdwp clone demo demo-copy

Help: herdwp help | herdwp --help | herdwp -h | herdwp -Help | herdwp /?
See README.txt for configuration, bundle syntax and safety notes.
Backup, clone, restore and delete require compatible MySQL client tools.
Management commands are experimental; test with disposable sites first.
'@
    return
}
$ErrorActionPreference = 'Stop'
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
function Step($Message) { ShowText "`n==> $Message" -ForegroundColor Cyan }
function CheckExit($Message) { if ($LASTEXITCODE -ne 0) { throw "$Message (exit $LASTEXITCODE)" } }
function WP { & $script:php '-d' 'memory_limit=1024M' $script:phar @args | Out-Host; CheckExit 'WP-CLI failed' }
. (Join-Path $PSScriptRoot 'paths.ps1')
function ReadBundle([string]$Name, [string[]]$Stack = @()) {
    if ($Name -notmatch '^[a-zA-Z0-9_-]+(?:\.conf)?$') { throw "Invalid bundle name: $Name" }
    if (!$Name.EndsWith('.conf',[StringComparison]::OrdinalIgnoreCase)) { $Name += '.conf' }
    $file = Join-Path $script:bundleRoot $Name
    if ($Stack -contains $file) { throw "Circular bundle include: $file" }
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Bundle not found: $file" }
    $lineNo = 0
    foreach ($raw in Get-Content -LiteralPath $file) {
        $lineNo++
        $line = $raw.Trim()
        if (!$line -or $line.StartsWith('#')) { continue }
        $parts = @($line.Split(',') | ForEach-Object { $_.Trim() })
        $kind = 'plugin'; $source = ''; $value = ''
        if ($parts[0] -eq 'include' -and $parts.Count -eq 2) {
            ReadBundle $parts[1] ($Stack + $file)
            continue
        } elseif ($line -match '^https://') { $source = 'url'; $value = $line }
        elseif ($parts.Count -eq 2 -and $parts[0] -in @('wp','url','file')) { $source = $parts[0]; $value = $parts[1] }
        elseif ($line -match '^(plugin|theme),\s*(https://.+)$') { $kind = $Matches[1]; $source = 'url'; $value = $Matches[2] }
        elseif ($parts.Count -eq 3 -and $parts[0] -in @('plugin','theme')) { $kind = $parts[0]; $source = $parts[1]; $value = $parts[2] }
        else { throw "Invalid bundle directive at ${file}:${lineNo}" }
        switch ($source) {
            'wp' { if ($value -notmatch '^[a-zA-Z0-9_-]+$') { throw "Invalid WordPress.org slug: $value" } }
            'url' { $uri = $null; if (![Uri]::TryCreate($value,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -ne 'https') { throw "Only HTTPS package URLs are supported." } }
            'file' { $value = SettingPath $value (Split-Path -Parent $file); if (!(Test-Path -LiteralPath $value -PathType Leaf) -or $value -notmatch '\.zip$') { throw "ZIP not found: $value" } }
            default { throw "Unknown package source: $source" }
        }
        [pscustomobject]@{ Kind=$kind; Source=$source; Value=$value }
    }
}
function GetCore([string]$Version, [string]$Locale, [string]$CacheRoot) {
    if ($Locale -notmatch '^[a-zA-Z0-9_]+$') { throw 'Invalid locale.' }
    if ($Version -in @('beta','rc')) {
        if (!$AllowPrerelease) { throw 'Prerelease channel requires -AllowPrerelease.' }
        if ($OfflineCore) { throw 'Use an explicit prerelease version offline.' }
        $Version=FindPrerelease $Version
        ShowText "Selected published prerelease: $Version"
    }
    $localeRoot = Join-Path $CacheRoot $Locale
    New-Item -ItemType Directory -Path $localeRoot -Force | Out-Null
    $marker = Join-Path $localeRoot 'latest.txt'
    if (!$Version -or $Version -eq 'latest') {
        if ($OfflineCore) {
            if (!(Test-Path -LiteralPath $marker)) { throw 'No cached latest version. Run once online.' }
            $Version = (Get-Content -LiteralPath $marker -Raw).Trim()
        } else {
            Step "Checking latest WordPress version ($Locale)"
            $response = Invoke-RestMethod -Uri "https://api.wordpress.org/core/version-check/1.7/?version=0.0&locale=$Locale" -TimeoutSec 30
            $offer = $response.offers | Where-Object { $_.response -eq 'upgrade' -and $_.locale -eq $Locale } | Select-Object -First 1
            if (!$offer) { throw "No upgrade offer for $Locale. Specify wordpressVersion explicitly or use -OfflineCore with an existing cache." }
            $Version = [string]$offer.current
        }
        $isLatest = $true
    } else { $isLatest = $false }
    if (!(TestCoreVersion $Version)) { throw "Invalid WordPress version: $Version" }
    $prerelease=$Version -match '-(?:beta|RC)\d+$'
    if ($prerelease) { $Version=$Version -replace '-rc','-RC' -replace '-beta','-beta' }
    if ($prerelease -and !$AllowPrerelease) { throw 'Prerelease core requires -AllowPrerelease.' }
    if ($prerelease -and $Locale -ne 'en_US') { throw 'Official prerelease downloads use en_US. Pass -WordPressLocale en_US.' }
    $cached = Join-Path $localeRoot $Version
    if ($script:projectCoreZip) {
        return (RestoreProjectCore $script:projectCoreZip $cached $Version)
    }
    if (!(Test-Path -LiteralPath $cached -PathType Container)) {
        if ($OfflineCore) { throw "Core not cached: $Version ($Locale)" }
        $stage = Join-Path $localeRoot ('.download-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $stage | Out-Null
        try {
            Step "Downloading and caching WordPress $Version ($Locale)"
            if ($prerelease) { DownloadPrerelease $Version $stage }
            else {
                WP core download --skip-content "--version=$Version" "--locale=$Locale" "--path=$stage"
                WP core verify-checksums "--version=$Version" "--locale=$Locale" "--path=$stage"
            }
            if (Test-Path -LiteralPath $cached) { throw 'Another process populated this cache; retry.' }
            Move-Item -LiteralPath $stage -Destination $cached
        } finally { if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force } }
    } else { Step "Reusing cached WordPress $Version ($Locale)" }
    if ($isLatest -and !$OfflineCore) { Set-Content -LiteralPath $marker -Value $Version -Encoding Ascii }
    return $cached
}
function InstallPackages($Packages) {
    # Install themes in order; the last theme directive is the active theme.
    $seen = @{}
    foreach ($package in $packages) {
        $key = "$($package.Kind)|$($package.Value)"
        $install = if ($package.LocalZip) { $package.LocalZip } else { SavePackageArchive (GetPackage $package) }
        if ($package.Kind -eq 'theme') {
            Step "Installing/activating theme $(if ($package.Source -eq 'url' -and !$script:maskEnabled) { '[remote ZIP]' } else { $package.Value })"
            WP theme install $install --activate
        } elseif (!$seen.ContainsKey($key)) {
            Step "Installing/activating plugin $(if ($package.Source -eq 'url' -and !$script:maskEnabled) { '[remote ZIP]' } else { $package.Value })"
            WP plugin install $install --activate
            $seen[$key] = $true
        }
    }
}
. (Join-Path $PSScriptRoot 'local-sources.ps1')
. (Join-Path $PSScriptRoot 'management.ps1')
. (Join-Path $PSScriptRoot 'bulk-cleanup.ps1')
. (Join-Path $PSScriptRoot 'backups.ps1')
. (Join-Path $PSScriptRoot 'extras.ps1')
. (Join-Path $PSScriptRoot 'projects.ps1')
. (Join-Path $PSScriptRoot 'project-modes.ps1')
. (Join-Path $PSScriptRoot 'redaction.ps1')
. (Join-Path $PSScriptRoot 'config-upgrade.ps1')
. (Join-Path $PSScriptRoot 'developer.ps1')
. (Join-Path $PSScriptRoot 'regression.ps1')
. (Join-Path $PSScriptRoot 'local-https.ps1')
$locationChanged = $false
try {
    if ($Site -eq 'setup') { . (Join-Path $PSScriptRoot 'setup.ps1'); if (!$Config) { $Config=$env:HERDWP_CONFIG }; InvokeHerdWPSetup $Config; return }
    if ($Site -in @('self-update','uninstall')) {
        $managed=Join-Path $env:LOCALAPPDATA 'HerdWP\bin'
        if ($PSScriptRoot -ine $managed -or !(Test-Path -LiteralPath (Join-Path $managed '.herdwp-managed'))) { throw 'This is a source checkout/custom installation. Use Git or the release ZIP instead.' }
        & (Join-Path $PSScriptRoot 'install.ps1') -Check:$Check -SkipSetup -AllowPrerelease:$AllowPrerelease -Uninstall:($Site -eq 'uninstall'); return
    }
    if ($Check) { throw '-Check requires self-update.' }
    if ($Site -eq 'selftest' -and !$Full -and !$UpgradeConfig) { RunRegression; return }
    if ($Site -eq 'validate') { if (!$Bundle) { throw 'Specify project directory.' }; $m=ReadTestSpec $Bundle; $null=GetTestChecks $m; $null=GetTestCases $m; ShowText 'Manifest and source paths passed structural validation.'; return }
    # Explicit argument > environment variable > private per-user config > legacy adjacent config.
    if (!$Config) { $Config = $env:HERDWP_CONFIG }
    if (!$Config) {
        $privateConfig = Join-Path $env:LOCALAPPDATA 'HerdWP\herdwp.conf.json'
        if (Test-Path -LiteralPath $privateConfig -PathType Leaf) { $Config = $privateConfig }
        else { $Config = Join-Path $PSScriptRoot 'herdwp.conf.json' }
    }
    $Config = SettingPath $Config (Get-Location).Path
    if (!(Test-Path -LiteralPath $Config -PathType Leaf)) { throw "Missing config: $Config. Copy herdwp.conf.example.json to your private location and set HERDWP_CONFIG." }
    $Config = (Resolve-Path -LiteralPath $Config).Path
    $c = ReadPrivateConfig $Config
    $base = Split-Path -Parent $Config
    InitRedaction $c
    if ($Site -eq 'config') { if ($Bundle -ne 'upgrade') { throw 'Usage: herdwp config upgrade [-Preview]' }; UpgradeConfigFile $Config -PreviewOnly:$Preview; return }
    $script:bundleRoot = SettingPath $c.bundleDirectory $base

    $cacheRoot = SettingPath $c.cacheDirectory $base
    if (!$Site -or $Site -eq 'menu') { ShowMenu; return }
    $script:packageRoot = if ($c.packageCacheDirectory) { SettingPath $c.packageCacheDirectory $base } else { Join-Path (Split-Path -Parent $cacheRoot) 'package-cache' }
    $script:packageVault = if ($c.packageVaultDirectory) { SettingPath $c.packageVaultDirectory $base } else { Join-Path $env:LOCALAPPDATA 'HerdWP\package-vault' }
    $script:backupRoot=if ($c.backupDirectory) { SettingPath $c.backupDirectory $base } else { Join-Path $env:LOCALAPPDATA 'HerdWP\backups' }
    AssertLocalStorageSeparation
    if ($Site -eq 'selftest') { RunRegression; return }
    if ($Site -in @('test','matrix','sync','check','info','logs')) {
        if (!$Bundle) { throw 'Specify project or site name. See herdwp help.' }
        if ($Site -in @('test','matrix') -and $Preview) { RunProjectMatrix $Bundle; return }
        if ($c.database.host -ne '127.0.0.1') { throw 'Local database only.' }
        $port=[int]$c.database.port; if ($port -lt 1 -or $port -gt 65535) { throw 'Invalid database port.' }
        $root=SettingPath $c.herdRoot $base; $script:phar=SettingPath $c.wpCliPhar $base
        $script:php=(& php -r 'echo PHP_BINARY;') -join ''; CheckExit 'Cannot locate PHP'
        switch ($Site) {
            'test' { RunProjectMatrix $Bundle }
            'matrix' { RunProjectMatrix $Bundle }
            'sync' { if (!$Target) { throw 'Specify target site.' }; SyncProjectSource $Bundle $Target }
            'check' { if (!$Target) { throw 'Specify target site.' }; InvokeSiteChecks $Target $Bundle $PhpVersion }
            'info' { $i=OpenDeveloperSite $Bundle; ShowText "Site: $($i.url)"; ShowText (WPValue eval-file (Join-Path $PSScriptRoot 'project-inventory.php') --skip-plugins --skip-themes "--path=$($i.path)") }
            'logs' { $i=OpenDeveloperSite $Bundle; $log=Join-Path $i.path 'wp-content/debug.log'; if (Test-Path -LiteralPath $log) { AssertLocalPath $log; Get-Content -LiteralPath $log -Tail 80 | ShowNative } else { ShowText 'No WordPress debug log.' } }
        }; return
    }
    if ($Site -eq 'vault') { ShowVault; return }
    if ($Site -eq 'update') { if (!$Bundle) { throw 'Usage: herdwp update <project-directory> [-Preview]' }; UpdateProjectLock $Bundle; return }
    if ($Site -eq 'cache' -and $Bundle -in @('warm','import')) {
        if ($Bundle -eq 'import') { if (!$Target -or $All) { throw 'Usage: herdwp cache import <zip>' }; $null=SavePackageArchive (SettingPath $Target (Get-Location).Path); ShowText 'Private package pinned.'; return }
        if ($All -and $Target) { throw 'Choose a named bundle or -All.' }
        $names=if ($All) { @(Get-ChildItem -LiteralPath $script:bundleRoot -File -Filter '*.conf' | ForEach-Object Name) } elseif ($Target) { @($Target) } else { @($c.defaultBundle) }
        $items=@(); foreach ($n in $names) { $items+=@(ReadBundle $n) }
        $null=PrepareBundlePackages $items; ShowText 'Bundle packages cached and pinned.'; return
    }
    if ($Site -eq 'cache') { CacheAction; return }
    if ($Site -eq 'ssl') { SSLAction; return }
    if ($Site -eq 'doctor') { DoctorAction; return }
    if ($Site -eq 'unpack') {
        if (!$Bundle -or !$Target -or $Finish) { throw 'Usage: herdwp unpack <project-directory> <new-site>' }
        $unpackSource=$Bundle; $Site=$Target; $Bundle=$null
    }
    $action = 'create'
    if ($Site -in @('list','delete','backup','restore','clone','login','bundles','backups','prune','reset','pack','cleanup')) { $action=$Site; $Site=$Bundle; $Bundle=$null }
    if ($All -and $Pick -and $action -eq 'prune') { throw 'Choose -All or -Pick, not both.' }
    if ($Sites -and $action -ne 'cleanup') { throw '-Sites requires cleanup.' }
    if ($Purge -and $action -notin @('delete','cleanup')) { throw '-Purge requires delete or cleanup.' }
    if (($All -or $Preview) -and $action -notin @('prune','cleanup')) { throw 'Options require prune or cleanup.' }
    if ($Keep -ge 0 -and $action -ne 'prune') { throw '-Keep requires prune.' }
    if ($UnknownOwner -and ($action -notin @('backups','prune') -or $Incomplete -or $Orphaned -or $Keep -ge 0)) { throw '-UnknownOwner requires backups or prune without -Incomplete, -Orphaned or -Keep.' }
    if ($Incomplete -and ($action -notin @('backups','prune') -or $Orphaned -or $Keep -ge 0)) { throw '-Incomplete requires backups or prune without -Orphaned or -Keep.' }
    if ($Orphaned -and $action -notin @('backups','prune')) { throw '-Orphaned requires backups or prune.' }
    if ($action -in @('backups','prune')) {
        $root=SettingPath $c.herdRoot $base
        if (!(Test-Path -LiteralPath $root -PathType Container)) { throw 'Herd root missing; cannot classify orphaned backups safely.' }
        $script:backupRoot=if ($c.backupDirectory) { SettingPath $c.backupDirectory $base } else { Join-Path $env:LOCALAPPDATA 'HerdWP\backups' }
        BackupAction; return
    }
    if ($action -eq 'cleanup') { if ($Site -or $Target) { throw 'Use cleanup -Sites "one,two" or -All.' }; $Site='placeholder' }
    if ($action -eq 'list' -or $action -eq 'bundles') { $Site='placeholder' }
    if ($action -eq 'create') {
        if ($Pick) { $Bundle = PickBundle }
        if (!$Bundle) { $Bundle = $c.defaultBundle }
        $packages = @()
        if ($Bundle -and !$unpackSource) { $packages = @(ReadBundle $Bundle) }
    }
    if ($action -eq 'restore') { $backupSource=$Site; $Site='placeholder' }
    if ($Site -cnotmatch '^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$') { throw 'Use a lowercase DNS label, up to 63 characters.' }
    if (!$Title) { $Title = $Site }
    if (!$c.admin.user -or !$c.admin.password -or !$c.admin.email -or $c.admin.password -eq 'CHANGE-ME' -or $c.admin.email -eq 'you@example.com') { throw 'Set admin.user, admin.password and admin.email in the config first.' }
    if ($c.admin.email -notmatch '^[^\s@]+@[^\s@]+\.[^\s@]+$') { throw 'Invalid administrator email.' }
    if ($c.database.host -ne '127.0.0.1') { throw 'This local-only installer requires database.host = 127.0.0.1.' }
    $port = [int]$c.database.port
    if ($port -lt 1 -or $port -gt 65535) { throw 'Invalid database port.' }
    $db = 'wp_' + $Site.Replace('-', '_')
    if ($db.Length -gt 64) { throw 'Database name exceeds 64 characters; use a shorter site name.' }
    $root = SettingPath $c.herdRoot $base
    if (!(Test-Path -LiteralPath $root -PathType Container)) { throw "Herd folder not found: $root" }
    $dir = Join-Path $root $Site
    if ($action -eq 'create' -and !$Finish -and (Test-Path -LiteralPath $dir)) { throw "Site folder already exists: $dir. Nothing will be overwritten. Use -Finish only to complete an existing local installation." }
    $script:phar = SettingPath $c.wpCliPhar $base
    if (!(Test-Path -LiteralPath $script:phar -PathType Leaf)) { throw "WP-CLI PHAR not found: $script:phar" }
    $null = Get-Command herd -ErrorAction Stop
    $script:php = (& php -r 'echo PHP_BINARY;') -join ''
    CheckExit 'Cannot locate PHP'
    if (!(Test-Path -LiteralPath $script:php -PathType Leaf)) { throw 'Cannot resolve Herd PHP executable.' }
    $script:packageRoot = if ($c.packageCacheDirectory) { SettingPath $c.packageCacheDirectory $base } else { Join-Path (Split-Path -Parent $cacheRoot) 'package-cache' }
    $script:backupRoot = if ($c.backupDirectory) { SettingPath $c.backupDirectory $base } else { Join-Path $env:LOCALAPPDATA 'HerdWP\backups' }
    if ($unpackSource) {
        $project=ReadProject $unpackSource
        $c.wordpressVersion=$project.wordpress.version; $c.locale=$project.wordpress.locale
        $c.tablePrefix=$project.database.tablePrefix; $c.debug=[bool]$project.environment.debug
        $c.https=[bool]$project.environment.https
        if (!$PhpVersion) { $PhpVersion=$project.php }
        ShowText "Project database target: $($project.database.engine) $($project.database.version) (using configured local service; version is advisory)"
    }
    if ($WordPressVersion) { $c.wordpressVersion=$WordPressVersion; $script:projectCoreZip=$null }
    if ($WordPressLocale) { $c.locale=$WordPressLocale; $script:projectCoreZip=$null }
    if (!$PhpVersion -and $c.phpVersion) { $PhpVersion=[string]$c.phpVersion }
    if ($action -eq 'create' -and $PhpVersion) {
        if ($PhpVersion -notmatch '^\d+\.\d+$') { throw 'PHP version must be major.minor.' }
        $selectedBin=Join-Path $env:USERPROFILE ('.config\herd\bin\php'+$PhpVersion.Replace('.','')+'\php.exe')
        if (!(Test-Path -LiteralPath $selectedBin -PathType Leaf)) { throw "Install PHP $PhpVersion in Herd first." }
        $script:php=$selectedBin
    }
    if ($action -eq 'pack') { if ($WarmBundle) { $null=PrepareBundlePackages @(ReadBundle $WarmBundle) }; PackProject $Site $Target; return }
    # Windows PowerShell 5.1 native argument passing is unreliable for embedded quotes.
    foreach ($v in @($Title, $c.admin.user, $c.admin.password, $c.admin.email, $c.database.user, $c.database.password)) {
        if ([string]$v -match '["\r\n]') { throw 'Double quotes and line breaks are not supported in these settings.' }
    }
    if ($action -ne 'create') { if ($action -eq 'restore') { $Site=$backupSource }; ManageAction; return }
    if (!$unpackSource) { Step 'Preparing bundle packages before installation'; $packages=@(PrepareBundlePackages $packages) }
    if ($Finish) {
        if (!(Test-Path -LiteralPath $dir -PathType Container)) { throw "Site folder not found: $dir" }
        Push-Location -LiteralPath $dir
        $locationChanged = $true
        if ($PhpVersion) { UseSitePHP $dir $PhpVersion }
        WP core is-installed
        $expectedUrl = if ($c.https) { "https://$Site.$($c.tld)" } else { "http://$Site.$($c.tld)" }
        $actualDb = (& $script:php '-d' 'memory_limit=1024M' $script:phar config get DB_NAME --type=constant) -join ''
        CheckExit 'Cannot read database name'
        $actualUrl = (& $script:php '-d' 'memory_limit=1024M' $script:phar option get siteurl --skip-plugins --skip-themes) -join ''
        CheckExit 'Cannot read site URL'
        if ($actualDb.Trim() -ne $db -or $actualUrl.Trim().TrimEnd('/') -ne $expectedUrl) { throw 'Existing site database or URL does not match the requested local site.' }
        Step 'Finishing existing installation (no database creation or content cleanup)'
        Step 'Refreshing permalink rules'
        WP rewrite flush
        SetHerdTrust $dir
        InstallPackages $packages
        ShowText "`nSite ready: $expectedUrl" -ForegroundColor Green
        ShowText "Admin: $expectedUrl/wp-admin/"
        if (!$NoOpen -and ($Login -or $c.autoLogin)) { OpenLogin $dir $expectedUrl } elseif (!$NoOpen -and $c.openBrowser) { Start-Process "$expectedUrl/wp-admin/" }
        return
    }
    Step "Checking database on 127.0.0.1:$port"
    $payload = @{ host='127.0.0.1'; port=$port; user=[string]$c.database.user; password=[string]$c.database.password; name=$db; mode='check' }
    $helper = Join-Path $PSScriptRoot 'database.php'
    $payload | ConvertTo-Json -Compress | & $script:php $helper 2>&1 | ShowNative
    CheckExit 'Database preflight failed. Check Herd service, port and credentials.'
    $core = GetCore $c.wordpressVersion $c.locale $cacheRoot
    Step "Creating $dir"
    New-Item -ItemType Directory -Path $dir | Out-Null
    Push-Location -LiteralPath $dir
    $locationChanged = $true
    Step 'Copying clean cached core into site'
    Get-ChildItem -LiteralPath $core -Force | Copy-Item -Destination $dir -Recurse -Force
    Step 'Creating database'
    $payload.mode = 'create'
    $payload | ConvertTo-Json -Compress | & $script:php $helper 2>&1 | ShowNative
    CheckExit 'Database creation failed'
    if ($PhpVersion) { UseSitePHP $dir $PhpVersion }
    WP config create "--dbname=$db" "--dbuser=$($c.database.user)" "--dbpass=$($c.database.password)" "--dbhost=127.0.0.1:$port" "--dbprefix=$($c.tablePrefix)"
    $url = "http://$Site.$($c.tld)"
    if ($c.https) {
        Step 'Enabling Herd HTTPS'
        & herd secure $Site 2>&1 | ShowNative
        CheckExit 'Herd HTTPS setup failed'
        $url = "https://$Site.$($c.tld)"
    }
    Step 'Installing WordPress and administrator'
    WP core install "--url=$url" "--title=$Title" "--admin_user=$($c.admin.user)" "--admin_password=$($c.admin.password)" "--admin_email=$($c.admin.email)" --skip-email
    WP config set WP_ENVIRONMENT_TYPE local
    foreach ($key in @('WP_DEBUG','WP_DEBUG_LOG','SCRIPT_DEBUG')) {
        $value = if ($c.debug) { 'true' } else { 'false' }
        WP config set $key $value --raw
    }
    WP config set WP_DEBUG_DISPLAY false --raw
    if ($c.debug) { WP config set WP_DEVELOPMENT_MODE all }
    Step 'Configuring pretty permalinks'
    if ($unpackSource) { WP option update permalink_structure ([string]$project.environment.permalinks) } else { WP option update permalink_structure '/%postname%/' }
    WP rewrite flush
    if ($c.cleanContent) {
        Step 'Removing default sample posts and pages'
        WP eval-file (Join-Path $PSScriptRoot 'clean-content.php') --skip-plugins --skip-themes
    }
    SetHerdTrust $dir
    if ($unpackSource) { InstallProject $project } else { InstallPackages $packages }
    WP core is-installed
    ShowText "`nSite ready: $url" -ForegroundColor Green
    ShowText "Admin: $url/wp-admin/`nDatabase: $db`nFolder: $dir`nUsername: $($c.admin.user)"
    if (!$NoOpen -and ($Login -or $c.autoLogin)) { OpenLogin $dir $url } elseif (!$NoOpen -and $c.openBrowser) { Start-Process "$url/wp-admin/" }
} catch {
    ShowText "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'No existing site or database is automatically deleted. If installation partially completed, inspect the new folder/database before retrying.'
    exit 1
} finally { if ($locationChanged) { Pop-Location } }
