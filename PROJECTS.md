# HerdWP reproducible projects — proposed v0.7 design

A project is a portable recipe, not a full backup. The live Herd site remains the working directory. Pack exports to a separate Git checkout; unpack provisions a new Herd site. Neither changes the live source nor pushes to Git automatically.

Proposed commands (not implemented in v0.6):

```
herdwp pack demo D:\Git\demo-project
herdwp unpack D:\Git\demo-project demo-test
herdwp unpack D:\Git\demo-project demo-php84 -PhpVersion 8.4
```

Proposed repository:

```
herdwp.project.json        # portable environment and exact package lock
src/plugins/my-plugin/     # project-owned source, explicitly selected
src/themes/my-theme/       # project-owned source, explicitly selected
bundles/                   # optional frozen copy of relevant recipes
fixtures/                  # optional synthetic seed data, reviewed before commit
.gitignore                 # credentials, db dumps, archives, generated files
```

Example manifest (illustrative):

```json
{
  "format": 1,
  "wordpress": {"version": "7.1.5", "locale": "en_GB"},
  "php": "8.4",
  "database": {"engine": "mysql", "version": "8.4", "tablePrefix": "wp_"},
  "environment": {"https": true, "debug": true, "permalinks": "/%postname%/"},
  "packages": [
    {"kind": "plugin", "slug": "query-monitor", "source": "wordpress.org", "version": "EXACT_VERSION", "active": true},
    {"kind": "plugin", "slug": "my-plugin", "source": "project", "path": "src/plugins/my-plugin", "active": true}
  ],
  "activeTheme": "EXACT_THEME_SLUG",
  "bundle": "basic-wordpress-install"
}
```

Pack should capture actual installed versions and activation state, not merely the original bundle (which can change). WordPress.org packages resolve by exact version and checksum where available. Arbitrary URLs need an immutable versioned asset and SHA-256 or a private package cache with pinned hash; latest URLs cannot guarantee reproduction. Premium files must not be pushed without distribution rights. Unpack should fail on unavailable exact versions rather than silently install latest. Explicit vendoring is an opt-in alternative.

Do not export wp-config.php, database passwords, admin credentials, salts, private download URLs, licence keys, .env, logs, uploads or SQL by default. Use private local JSON for connection settings. Database engine and version describe compatibility requirements, not a host/password. SQL snapshots can contain secrets and personal information; use deliberately prepared test fixtures for Git instead.

PHP isolation: use Herd's per-site isolation and ensure WP-CLI uses that same PHP executable. Verify the installed PHP version and database version before provisioning. Do not change global PHP version as a side effect. Confirm Herd Windows CLI syntax and behavior in integration tests before implementing.

Working source may be copied into the site or linked from the repo for development. Links need explicit ownership and safe handling; current backup/delete commands reject reparse points. Start with copy-based install, then consider safe sync or link support. No auto commit/push. Never overwrite a nonempty project repository or existing site without explicit safe update semantics.

Test matrix: install from clean repo into a new site; test exact core, plugin/theme versions and activation, PHP isolation, fixture loading, no secret leakage, and delete/recreate. Later allow multiple PHP/WordPress combinations and run project test commands.


v0.7.5: Theme-free projects (including plugin-only manifests) are accepted.
If themes are listed, exactly one must be active. Core is downloaded with
--skip-content, and unpack does not install an unrecorded default theme.
A theme-free site may not render its frontend. Existing UTF-8 BOM manifests
remain readable; new packs write UTF-8 without BOM.

## v0.8: portable archives, lock files and plugin repositories

Add optional `projects` to the private configuration:

```json
"projects": {
  "defaultPackMode": "archives",
  "defaultUnpackMode": "locked",
  "generateGitignore": true,
  "privatePackages": {
    "plugin:my-premium-plugin": "D:\\Packages\\my-premium-plugin.zip"
  }
}
```

Public default is `manifest`; CLI flags `-ManifestOnly`, `-IncludeArchives`,
`-Portable` override it. Archive modes require ARCHIVES confirmation unless
`-Yes`. Archives mode embeds private ZIPs; portable also embeds official ZIPs
and a ZIP of the clean cached WordPress core (not the live site's core tree).
Archive names are content hashes. Never commit licensed packages to a public
repository. Gitignore creation never overwrites an existing file.

`herdwp unpack <project> <site>` uses `herdwp.lock.json` when present (legacy
format-1 project-only manifests still work). `-Locked`, `-Flexible`, `-Latest`
override the private default. Flexible tries exact dependencies first and
only substitutes on recognized availability failures, with a numeric same-or-
newer version check; integrity failures are fatal. Latest resolves current
WordPress.org packages and private packages via explicit private mappings.
Private mapping values are local ZIP paths or HTTPS URLs, which can also use
local repository URL mapping. No private paths or URLs are added to manifests.
The installed replacement versions are reported, not written into the existing
project automatically. Core and PHP are independently overridden by
`-WordPressVersion`, `-WordPressLocale`, and `-PhpVersion`.

`herdwp update <project> -Preview` resolves current dependencies and displays
versions; local cache/vault may be populated, project files are not modified.
Without `-Preview`, it updates the lock and adds new embedded archives where
applicable after confirmation. Old archives are retained; review Git diffs and
remove unwanted historical ZIPs explicitly. Repack into a new directory for a
new full snapshot; no existing project overwrite or automatic Git commit/push.
`herdwp vault` lists hashes and verifies stored archives. Normal cache pruning
does not remove the vault.

### Direct plugin repository testing

See `examples/plugin-project/` for a working layout with the manifest beside
plugin source. `sourcePath: "."` and explicit `sourceFiles` are copied into
wp-content/plugins/<slug>. Include built assets and dependencies if required.
Never include `.git`, private configs, credentials, or database files. Source
copying is one-way; edit the Git checkout and unpack a fresh disposable site.
Project and lock describe dependencies, not immutable source snapshots: commit
source files to Git for a reproducible source revision.

```cmd
herdwp unpack "D:\Git\my-plugin" stabletest -WordPressVersion latest -NoOpen
herdwp unpack "D:\Git\my-plugin" betatest -WordPressVersion 7.2-beta5 -WordPressLocale en_US -AllowPrerelease -NoOpen
herdwp unpack "D:\Git\my-plugin" latestbeta -WordPressVersion beta -WordPressLocale en_US -AllowPrerelease -NoOpen
```

The beta/rc channels select the highest published version of that type in the
WordPress.org release archive, which may be historical if a newer stable
release exists. Explicit beta/RC numbers are preferable for reproducible tests.
Prereleases use the official English ZIP and its published MD5 checksum over
HTTPS, then verify the internal version and remove bundled plugins/themes.
MD5 is not a cryptographic authenticity guarantee. No nightly/trunk support.
The portable archive hash verifies exact archive bytes, not publisher trust.
Use trusted manifests only; they install and execute PHP code. Database/PHP
versions remain dependent on the locally installed infrastructure. No DB or
upload fixtures, source sync, automated matrix runner or remote vault export
in this release. Windows fixture CI is included but not yet run remotely.

## v0.9 developer workflows

Use the bundled `herdwp.project.schema.json`, `AGENTS.md` and runnable
`examples/plugin-project` to create a manifest directly in any plugin repo.
The optional `testing.matrix.wordpress`, `testing.matrix.php`, `testing.checks`
and `testing.scripts` define compatibility environments and PHP functional
checks. `herdwp validate` performs offline structural/path validation;
`herdwp matrix <project> -Preview` lists cases; `herdwp test <project>` runs them.
Use `-AllowPrerelease` for beta/RC and `-AllowProjectTests` for trusted PHP
scripts. `-Report <new-json>` records outcomes; `-Cleanup` deletes only successful
generated sites. Use `herdwp sync <project> <site> -Preview` and then `-Yes`
for intentional one-way package replacement, and `herdwp check` to retest.
See TESTING.md for the HerdWP regression runner and config migration.
