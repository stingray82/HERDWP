HerdWP v0.9.7 - Historical development notes
For current instructions use README.md and docs/. Earlier statements below describe the versions in which they were written. Pre-1.0 backup compatibility is not guaranteed.

HerdWP v0.5.0 - Backup management

New commands:
  herdwp backups                  List valid backups with date in ID, status, size and total
  herdwp backups demo             Filter by original site
  herdwp backups -Orphaned        Only backups whose site directory is absent
  herdwp prune                    Select individual orphaned backups interactively
  herdwp prune -All -Preview      Preview all orphaned backups, no changes
  herdwp prune -All               Remove all orphaned backups after confirmation
  herdwp prune demo               Remove all valid backups for demo (even if site exists)
  herdwp prune demo -Pick         Select individual backups for demo
  herdwp prune demo -Keep 2       Keep newest two; offer to remove older ones
  herdwp restore                  Select backup and enter a new site name
  herdwp delete demo -Purge       Safety backup, delete site/database, then remove its valid backups

Prune requires typing PRUNE unless -Yes is supplied. Preview never deletes.
Normal delete retains its mandatory safety backup. Purge explicitly removes it
along with other valid backups for that site and matching database configuration after successful site deletion.
Orphaned means no corresponding directory under the currently configured Herd
root, not proof that a database or site on a different machine is absent. If you
change Herd roots or move sites, inspect the list before pruning. Incomplete
backups are listed separately and may be explicitly pruned; malformed or linked
backup folders are still refused. Never
point backupDirectory at a web root or shared directory containing untrusted
backups. Restore trusted backups only; backups contain credentials and user data.
Do not run destructive commands concurrently or while editing backup folders.
Backup management lists and prunes without MySQL or Herd CLI; restore, clone,
backup and delete still require compatible SQL client executables. Local DB
connection stays configurable; switching from Laragon to Herd Pro requires
updating port/user/password and, if necessary, mysqlPath/mysqldumpPath. Existing
sites retain their original DB_HOST/credentials and data; migrate them separately.

Test on Windows: powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-BackupManagement.ps1
The fixture test uses only disposable files, no real database or Herd services.
This release has not been executed against Windows/Herd in the build environment.
Compression and automatic scheduled retention are deferred; -Keep is manual.

v0.4.2: Built-in help (herdwp help, --help, -h, -Help, /?). No configuration or services needed to display help. No installation or management logic changed.

v0.4.1 hotfix: replace rewrite structure with separate option update and rewrite flush calls to avoid WP-CLI nested process quoting failures on Windows. -Finish also flushes rewrite rules, without deleting content.

HerdWP v0.3 — Windows / Herd / WP-CLI
====================================
Extract outside your Herd web root. Add the extracted directory to PATH
(or run its herdwp.cmd directly). Replace v0.1 with this version after
backing up your old config. Copy your actual DB and admin settings into
a private copy of herdwp.conf.example.json; the old theme/plugins fields are replaced by bundles.
The config contains plaintext credentials: keep private and out of Git.

Start Herd's MySQL service first; confirm the port/user/password in Herd.
PHP mysqli, WP-CLI PHAR, and Herd CLI are required. Use PHP 8.4 if needed.
Herd's parked root and TLD must match the config. HTTPS may require Herd
certificate trust/setup. Existing folders and databases are never reused.

Usage:
  herdwp mysite
  herdwp mysite elementor
  herdwp mysite etch -Title "Etch test"
  herdwp mysite fluentcart -NoOpen
  herdwp mysite -OfflineCore
  herdwp mysite -Config C:\tools\other.conf.json

Config:
  defaultBundle: selected when no bundle argument is given.
  bundleDirectory: folder of .conf files, relative to the JSON config
    or absolute (environment variables such as %USERPROFILE% supported).
  cacheDirectory: clean core cache, similarly relative or absolute.
    Keep outside public website folders.
  wordpressVersion: latest (check WP version API each new site) or
    an explicit release number, e.g. 7.1.5.
  locale: WordPress locale, e.g. en_GB or en_US.

Core cache:
  cacheDirectory\locale\version\ contains a clean core-only tree.
  New releases are downloaded with --skip-content and checked against
  official checksums before being moved into the cache. Existing cached
  trees are copied, not modified. Old versions remain for pinned installs.
  If the version API fails, online installation stops; -OfflineCore
  explicitly reuses the last successfully resolved latest release or a
  pinned cached version. This flag does NOT make theme/plugin installs
  offline; choose local ZIPs for those. Delete a particular cached version
  manually to force a fresh download on the next online install.
  WP-CLI may also use its own archive cache. No plugin/theme caching yet.

Bundle syntax (one directive per line, # comments, no CSV quoting):
  include,basic-wordpress-install.conf
  theme,wp,hello-elementor
  wp,elementor
  https://github.com/proelements/proelements/releases/latest/download/pro-elements.zip
  plugin,wp,query-monitor
  plugin,url,https://example.com/plugin.zip
  plugin,file,C:\packages\premium-plugin.zip
  theme,url,https://example.com/theme.zip
  theme,file,C:\packages\premium-theme.zip

A bare HTTPS URL defaults to plugin. Explicit theme,url is required for
remote theme ZIPs. Local relative ZIP paths are resolved relative to their
bundle file. Includes are processed inline; circular includes are rejected.
Explicit bundle selection replaces the default; include it explicitly when
wanted. The last theme directive is the active theme; plugins are activated
in order, duplicate plugin sources skipped. Use trusted package URLs only;
URLs containing commas are not supported in comma-delimited directives.
Private vendor downloads must be accessible to WP-CLI (or use local ZIPs).
The example Etch bundle is a template: add your actual licensed ZIP.

Security and recovery:
  This is for local development only. Do not expose local sites publicly
  with shared admin passwords or root DB credentials. URLs and ZIPs execute
  third-party PHP code when installed/activated. No auto deletion of failed
  site installs; inspect and remove only the newly created site/database
  manually before retrying. Cache staging directories are cleaned on failure.

Validation: PHP helper syntax checked. Windows PowerShell/Herd/MySQL
end-to-end installation has not been executed in the build environment.

External configuration (v0.3):
  Copy herdwp.conf.example.json to a private directory, naming it
  herdwp.conf.json, and edit it. In CMD, set the path permanently:
    setx HERDWP_CONFIG "D:\Private\herdwp.conf.json"
  Open a new CMD window after setx, or set it for the current window:
    set "HERDWP_CONFIG=D:\Private\herdwp.conf.json"
  Selection priority: -Config, HERDWP_CONFIG,
  %LOCALAPPDATA%\HerdWP\herdwp.conf.json, adjacent herdwp.conf.json.
  Relative paths in JSON resolve relative to the selected JSON file.
  Set bundleDirectory to your existing shared Git checkout directory;
  included .conf names resolve within that directory, recursively.
  Local ZIP paths resolve relative to the bundle containing the directive.
  A bare URL is a plugin; theme,https://example.com/theme.zip is also
  supported as shorthand for theme,url,https://example.com/theme.zip.
  Only trusted local configuration files and packages should be used.
  The installer does not modify the shared bundle files.
  No live credentials are shipped. Keep private JSON outside the repo.

Fix v0.3.1:
  Fresh-install cleanup now uses WP-CLI eval-file and WordPress APIs,
  avoiding wp site empty and its suspected Windows child-process quoting
  issue. It removes posts and pages (and their comments), not all tables.
  To complete the bundle on an already-installed local site:
    herdwp demo -Finish
  -Finish verifies the expected database name and site URL, skips database
  creation and content cleanup, then installs the selected/default bundle.
  It can activate themes and plugins; use only on your intended test site.
  Existing private JSON and shared bundles are unchanged.

VERSION 0.4 (experimental management commands)
Keep your existing private JSON and bundles. Replace application files only.

herdwp list                         List WP folders under configured Herd root
herdwp bundles                      List configured .conf files
herdwp                              Prompt for site and bundle
herdwp newsite -Pick                Pick a bundle by number
herdwp newsite greenshift           Existing noninteractive creation
herdwp newsite -Login               Open admin with one-time local login
herdwp login newsite                Login to existing local HTTPS site
herdwp backup newsite               Create dated backup folder with files, database.sql, manifest.json
herdwp clone newsite copy           Backup source and restore as new site
herdwp restore "C:\path\to\backup-folder" restoredsite
herdwp delete newsite               Type name to confirm; mandatory safety backup
herdwp delete newsite -Yes          Skip confirmation, NOT backup
herdwp newsite -RefreshPackages     Force refresh of selected packages
herdwp newsite -OfflineCore -OfflinePackages  Use cached core and remote packages

Optional JSON properties (keep existing settings):
  "backupDirectory": "%LOCALAPPDATA%\\HerdWP\\backups",
  "packageCacheDirectory": "%LOCALAPPDATA%\\HerdWP\\package-cache",
  "autoLogin": false,
  "mysqlPath": "",
  "mysqldumpPath": ""

For backup/clone/restore/delete, install matching mysql.exe and mysqldump.exe
(or MariaDB equivalents), on PATH or configured with full paths above. Herd
services may not expose clients on PATH; use their actual binary paths. Backup
and restore use the configured local database server. Stop editing sites during
backup. Backups are private folders, not ZIP archives; they include wp-config.php
and all database contents. Never put backups in a web root or Git. Restore only
trusted backups created by HerdWP. Restore never overwrites an existing site or
database. Clone keeps existing users and passwords. Standard single-site WP only;
custom external files, multisite and external service configuration are not migrated.
Delete is restricted to matching local site names, URL and database convention;
review safety backup before removing it. Reparse points are refused for backups.

WordPress.org package versions are checked on each install. Remote ZIP URLs are
cached for 24 hours (not a guarantee of version checking); use -RefreshPackages
for immediate refresh. Local ZIPs are installed directly. URL credentials should
not be put in shared bundles. Package cache contains executable code; trust sources.
Auto-login is opt-in, local HTTPS only, token expires after 120 seconds and is
single-use. Do not expose/tunnel the site during auto-login or deploy login files.
Unused expired herdwp-login-*.php files may be removed manually; backups omit them.
The admin username must exist on the site (clones retain source users).

Testing: PHP syntax checked; PowerShell / Windows / Herd integration not executed.
Test on disposable sites before using delete or restoring important backups.

V0.6 ADDITIONS
herdwp / herdwp menu: interactive management menu.
herdwp doctor: environment, executable locations, PHP, WP-CLI and database connection (read-only).
herdwp cache: list recognised core folders and package cache entries.
herdwp cache prune -Preview: preview removal.
herdwp cache prune: confirm removal of listed entries. Does not clear WP-CLI own archive cache.
herdwp backup demo -Compress: ZIP website files; SQL and manifest remain separate.
Set compressBackups=true in private JSON to opt in for all backups, including safety backups.
Existing v0.5 directory backups remain supported. Restore only trusted backups.
herdwp reset demo: creates safety backup, drops and recreates the site's local database, installs fresh WordPress tables. Retains all website files, including uploads, plugins and themes; prior activation and settings are lost. Do not use on shared databases or non-disposable sites. Test first.
Do not edit a site during backup or run cache pruning concurrently with installs.
After pruning, offline install requires repopulating the cache; latest.txt is not a guarantee of cached files.
PowerShell Windows tests are not yet run. See tests/Test-ManagementExtras.ps1.
Project pack/unpack design is documented in PROJECTS.md; not implemented in this release.

v0.7 PROJECTS AND DEMO OUTPUT
herdwp pack demo "D:\Git\demo-project"
  Checks installed plugin/theme files against pinned official ZIPs. Matching
  packages are recorded by exact version and ZIP SHA256. Unverified packages
  must be explicitly approved, e.g. -IncludeSource "plugin:my-plugin,theme:my-theme".
  -VendorPackages copies all installed plugin/theme source instead. Review all
  source for secrets and redistribution rights. Pack does not run Git, overwrite
  existing project outputs, or copy DB data, core, media, MU plugins or root files.
  For an updated pack, use a new staging directory, review and merge into Git.
herdwp unpack "D:\Git\demo-project" demo2 -PhpVersion 8.4
  Creates a new site, new database and admin from private config, installs pinned
  dependencies and project source, and activates recorded packages. PHP version
  must already be installed in Herd. Database engine/version is advisory;
  connection details are taken from private config. No data snapshot is restored.
  Trust project source before unpacking; plugin activation executes PHP code.
  Use full backup/restore for data, uploads and settings not captured here.
  Do not use -Finish to recover a failed project unpack: it installs bundles,
  not project packages. Inspect failed site; use a new site name to retry.

Optional private JSON keys:
  "phpVersion": "8.4",
  "outputRedaction": { "enabled": true, "replacements": [
    {"find": "my-domain.com", "replace": "example.com"},
    {"find": "MY-SECRET-KEY", "replace": "[hidden]"} ] }
Replacement is literal and case sensitive; longest matches first, sequential.
-Redact / -NoRedaction override enabled for one command. Real URL/credentials
remain unchanged. Output masking is best-effort, not a security boundary:
external subprocesses, browser URLs, prompts, logs, process arguments, cached
packages and unlisted/encoded secret variants can still expose data. Never
record real credentials; use dummy keys for public recordings whenever possible.
Remote ZIP URLs are omitted from install progress when masking is disabled;
when enabled, matching strings in URLs are replaced for display. Add every
sensitive value or keep actual downloads off-screen. Private JSON is not packed.

Doctor uses doctor.php rather than inline quoted PHP. New fixture tests:
  powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Projects.ps1


v0.7.1: Shared path helper (paths.ps1) loaded by the main script and project fixture tests. Install all three updated scripts together. Project test now checks absolute and relative paths and requires the expected traversal rejection error. No changes to project provisioning or existing configuration.

0.7.2 PRIVATE PACKAGE ARCHIVES
Create and finish prefetch selected bundle before installing. All ZIPs are pinned by SHA256 in %LOCALAPPDATA%\HerdWP\package-vault (optional packageVaultDirectory). Ordinary cache prune does not delete this store. Keep it private and back it up separately. Pack tries official archives and existing cached ZIPs; only exact installed file matches qualify. Modified packages still require explicit source approval. Manifest references contain only hash and package identity, never URL or local path. On another machine import the exact ZIP using herdwp cache import "path.zip" or warm a bundle that still provides those bytes. Latest URLs may have changed; no substitution for pinned archive.
herdwp cache warm [bundle]
herdwp cache warm -All
herdwp pack <site> <project> -WarmBundle <bundle>

0.7.3 LOCAL PACKAGE MIRRORS
Add localPackageSources from the example JSON to your private configuration.
Set enabled=true and replace the example HTTPS prefix with your real public
package directory prefix (ending in /). The local directory is read-only.
Query strings and fragments are ignored for local filesystem resolution only.
For a download script, set urlPrefix to the exact HTTPS script path and
fileQueryParameter to the query parameter holding the relative ZIP filename.
All other authentication parameters are ignored locally; remote fallback, if
explicitly enabled, uses the unchanged original URL. No change to bundle files.
Local ZIPs take priority even with OfflinePackages or RefreshPackages.
Bundle warming and installation pin exact ZIPs to the separate private vault.
Run herdwp cache warm (or a named bundle) before packing older installations.
Test: powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-LocalSources.ps1

0.7.4 ARCHIVE MATCHING HOTFIX
Normalize Windows ZIP entry separators before comparing installed files.
Adds explicit forward/backslash archive fixtures.


v0.7.5: Theme-free projects (including plugin-only manifests) are accepted.
If themes are listed, exactly one must be active. Core is downloaded with
--skip-content, and unpack does not install an unrecorded default theme.
A theme-free site may not render its frontend. Existing UTF-8 BOM manifests
remain readable; new packs write UTF-8 without BOM.

v0.8: See PROJECTS.md for configurable pack modes, lock updates, archive-based
rebuilds, direct Git plugin source, and beta/RC testing. New private config
section is optional; existing configs and format-1 manifests remain readable.
Run tests\Test-ProjectModes.ps1 alongside the existing fixture suites.

v0.9 developer automation and regression testing
------------------------------------------------
See TESTING.md for the single-command test runner, release comparisons and
safe additive configuration upgrades. See AGENTS.md and the project schema
for AI-authored manifests, PHP/WordPress compatibility matrices and explicit
project-owned PHP functional test scripts. Run `herdwp help` for commands.
Normal commands do not write config changes. `herdwp config upgrade` or
`herdwp selftest -Full -UpgradeConfig` adds missing options with a backup.

v0.9.3 - Local HTTPS trust
New and restored sites get a managed MU plugin by default if Herd's public PEM CA is present. The plugin reads the current CA each PHP request, merges it with WordPress's CA bundle in a temporary file, and enables certificate/hostname verification for HTTPS on the configured reserved local TLD (single-label host, port 443). Local requests do not follow redirects, to prevent reuse of the local CA on external hosts; follow intended redirects explicitly as separate requests. Other requests are unchanged. No private keys, system trust store changes, or WordPress core edits. Only local WordPress environments use the helper. Custom HTTP clients that bypass the WordPress HTTP API are not covered.

  herdwp ssl status
  herdwp ssl trust <site>
  herdwp ssl trust -All
  herdwp ssl check <source> -Peer <target>
  herdwp ssl remove <site>

The trust command verifies managed local site identity and refuses to overwrite a non-managed MU plugin. If the CA is missing, automatic installation warns and explicit trust fails. SSL status checks file presence/PEM marker; PHP validates the CA and validity period when applying the bundle. The live SSL check performs a verified WordPress REST request to a peer. Configure localHttps.trustHerdCA=false to opt out of automatic installation; use ssl remove to remove an existing helper. Config upgrade adds the default settings with a backup. For older restores, the helper is refreshed from this machine. Packed projects exclude MU plugins; backups may retain the generated helper but not the CA itself. The actual trust certificate must be controlled by the local developer.

v0.9.4 - Database discovery and bulk site cleanup
--------------------------------------------------
DBngin: create a local MySQL service, choose a free TCP port and set database.host
(127.0.0.1), database.port, user and password in a separate private config.
Leave mysqlPath and mysqldumpPath empty for automatic discovery. Explicit paths
win. Otherwise HerdWP attempts to resolve the listener's mysqld.exe/mariadbd.exe
and its sibling clients; if process access is unavailable or tools are absent,
it tries PATH and then an unambiguous DBngin binary installation. Doctor displays
the actual selected tools, discovery method, versions and fallback warnings.
MySQL dump tools that advertise --set-gtid-purged use OFF for portable single
site dumps. Unsupported options are omitted (including --no-tablespaces).
Duplicate JSON object keys, including case variants, are rejected before config
loading/upgrading. Remove duplicates manually; no values are silently changed.

Bulk cleanup (menu option 19):
  herdwp cleanup
  herdwp cleanup -Purge
  herdwp cleanup -Sites "demo1,demo2" -Preview
  herdwp cleanup -Sites "demo1,demo2" -Yes
  herdwp cleanup -All -Preview
  herdwp cleanup -Sites "demo1,demo2" -Purge -Yes
Select numbers/ranges (1,3,5-8), or supply exact comma-separated names. Only
sites validated against the selected config's local database host/port, name
and URL are eligible. The complete selection is checked before any deletion,
then each site is rechecked and backed up before removal. -Purge additionally
removes valid backups with those site names and matching database ownership
from the configured backup root, including the new safety backups. No cache/vault
pruning is performed. Failure of one selected site is reported and remaining
sites are attempted; a nonzero exit indicates incomplete cleanup. A failed
site may be partially deleted, so inspect its safety backup before retrying.
To clean sites on a different database port, select that configuration explicitly.
Never use -All -Purge -Yes unless you really intend permanent removal of every
eligible site's files, database and backups.


v0.9.5.1 - Backup resilience and cleanup
-------------------------------------
Windows PowerShell 5.1: backup, directory and ZIP restoration, clone, site
cleanup, backup pruning and project source directory sync use extended-length
Windows file APIs (local drive paths only). No registry change or PowerShell 7
required. The C# helper is compiled in-process with Add-Type; restricted
language mode or application control may prevent it from loading. Reparse
points are refused, not followed. Backup copies verify entries and lengths;
compressed backups additionally verify each file SHA256 before deleting the
uncompressed copy. Stop modifying sites during backup. A completion manifest
is published only after SQL and file backup succeed, including compression.
A failed backup never authorizes deletion, even with -Purge. Pending metadata
and a lock distinguish unfinished and currently running backups.

  herdwp backups -Incomplete
  herdwp prune -Incomplete -All -Preview
  herdwp prune -Incomplete
  herdwp prune pluginbeta -Incomplete -Preview
  herdwp prune -Incomplete -All -Yes

Menu option 20: clean incomplete backups. Option 21: clean unknown-owner backups.
Menu option 9: prune orphaned
backups. All accept 1-13, 1,3,5-8, or all. Enter cancels. Restore selection
still requires exactly one backup. Incomplete backups are never restorable
and are excluded from normal retention/purge. The final -Yes example only
works for known current-owner backups; unknown-owner incomplete backups
require interactive confirmation and a warning. Other-profile backups are
never eligible for prune. Unknown-owner complete backups are listed but not
automatically pruned. Invalid manifests, unexpected folder names, linked paths
and active/locked backups are skipped for manual inspection. Do not run
multiple destructive operations concurrently.

New backup manifests store the local DB endpoint and Herd root (no new DB
credentials). Backups without valid ownership metadata are not restorable;
no ownership is inferred from WordPress files. Ordinary pruning protects them.
Use herdwp backups -UnknownOwner to list them and
herdwp prune -UnknownOwner -All -Preview to preview removal.
Use herdwp prune -UnknownOwner to select and confirm removal (no -Yes).
Explicit restore of a valid backup to a new site can target another local database profile. Always review the selected
configuration and preview before removing backups. If you relocate the Herd
root, historical backups with the old root will be protected from pruning.
