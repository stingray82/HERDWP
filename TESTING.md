# HerdWP v0.9 testing and upgrades

## One command for a candidate release

From the extracted candidate directory (or using the updated command on PATH):

```cmd
herdwp selftest
herdwp selftest -Full -Report "D:\HerdWP-Tests\v09-live.json"
```

To run both a previously extracted v0.8 release and this candidate against the same local infrastructure, and apply missing configuration defaults only after success:

```cmd
herdwp selftest -Full -Against "D:\Releases\HerdWP-v0.8" -UpgradeConfig -Report "D:\HerdWP-Tests\v09-regression.json"
```

The report destination must not exist and its parent directory must exist. `-Against` accepts an extracted trusted release directory, not a ZIP. It runs each release's own fixture suites; `-Full` additionally runs the same live workflow on each (requires v0.8+ project commands/example). This compares successful behavior, not timing or bit-for-bit binaries. Fixtures are isolated child PowerShell processes. The runner discovers new `Test-*.ps1` suites automatically, so future patch releases use the same command. CI runs the fixture-only command on Windows.

Live regression requires Herd, a configured local database and matching mysql/mysqldump tools, PHP 8.4, disk space, and internet access for initial stable WordPress download. It creates random `hwp-reg-...` sites with synthetic admin credentials, a separate config copy, core cache, package cache, vault and backup folder under `%LOCALAPPDATA%\HerdWP\regression-*`. It tests source installation, private archive import, portable packing, exact offline reconstruction with separate empty HerdWP caches, flexible/latest substitution using a synthetic versioned plugin, lock update preview/application, compressed backup, restore/clone with a database marker, reset, backup listing/prune preview, vault verification, isolated cache pruning and deletion of its successful test sites only. Releases with developer commands also run manifest validation, functional checks, source sync preview/application and a one-case compatibility matrix with JSON reporting. It does not purge your normal cache, vault, sites or backups. WP-CLI's own shared cache may still be used for the initial online install. On failure, the generated test sites/work folder are retained, with the failing phase printed and included in the report; inspect them before removing anything. The temporary standalone config copy is removed, but site configs and retained backups can contain local DB credentials: keep these private. `-Full` is not proof of every command, all PHP/DB versions, licensing, or a project's functional correctness.

## Configuration migration

```cmd
herdwp config upgrade -Preview
herdwp config upgrade
```

Adds missing optional settings recursively, preserves existing false/empty/custom values and private mappings. A same-directory `.bak-<id>` file preserves the original bytes when the updated JSON replaces the original atomically. Preview and repeated upgrades do not write when no settings are missing. Existing required connection details are not invented. Config files and backups contain secrets; keep them outside Git. Normal commands do not rewrite the config. `selftest -UpgradeConfig` is the opt-in automated upgrade path; if a test fails it leaves the config untouched. JSON indentation may change. Restore the backup manually if desired.

## Project tests

See AGENTS.md for creating a manifest from a real plugin repo and running smoke/functional tests. Example with shipped fixture:

```cmd
herdwp validate "examples\plugin-project"
herdwp matrix "examples\plugin-project" -Preview
herdwp test "examples\plugin-project" -AllowPrerelease -AllowProjectTests -Report "D:\HerdWP-Tests\example-matrix.json"
```

Use `-WordPressVersion latest` for a stable-only test. Add `-Cleanup` to delete successful generated sites. The example tests a real plugin function and bootstrap; it does not claim broad WordPress compatibility. `check` can re-run the same checks on a known site after `sync` without rebuilding.

## Scope not yet covered

No automated DB profile matrix, generic WP-CLI passthrough, database fixture import, same-name rebuild command, nightly WordPress channel, live source linking, or arbitrary shell commands in manifests. Multiple DB services can be selected using existing separate `-Config` files; use distinct site names. No Windows runtime tests were executed by the build environment; execute these on Windows and report failures.

## v0.9.1 hotfix
Explicitly load both compression assemblies before creating synthetic regression ZIPs. The regression fixture now exercises this preparation helper in a fresh process.

## v0.9.2 hotfix

Portable extraction and cache names use compact directory names; regression storage uses shorter child paths. Archive hashes in project manifests remain full SHA-256. Existing compact cache contents are compared file by file before reuse, and a conflicting cache is rejected. Cache listing and pruning recognize both old and new portable cache names. A legacy Windows path budget check reports an actionable error for excessively deep extraction paths; use a shorter cacheDirectory if needed. Added deep core path, compact cache, modified cache and overlong path fixtures. No Windows runtime verification was performed in the build environment.

### v0.9.3 local HTTPS
`selftest` now includes Test-LocalHttps.ps1. Full regression adds `ssl check` between two disposable sites after portable offline reconstruction. The previous release does not have to support this new check: it runs only when the release under test includes local-https.ps1. The full candidate test needs a valid local Herd CA and HTTPS on the local TLD. No verification bypass is used. If an explicit CA path is configured, the isolated regression config resolves it against the original config location.

### v0.9.4 database discovery and cleanup

`herdwp selftest` includes Test-DatabaseAndCleanup.ps1: duplicate keys (nested,
case variants, escapes), SQL capability flags, configured client priority,
mocked listener discovery, wrong database port refusal, selection/range parsing
and a filesystem-only bulk preview. Full live regression now previews and bulk
purges only its six explicitly named disposable sites; older baseline builds
continue to use individual deletion. Windows listener discovery itself requires
live verification. Test both configs independently with blank client paths:

```cmd
herdwp doctor -Config herdwp.dbngin.json
herdwp selftest -Full -Config herdwp.dbngin.json
herdwp selftest -Full -Config herdwp.conf.json
```

Use an untouched v0.9.3 release with `-Against` if comparing releases. Check the
reported client executable paths and that MySQL GTID warnings no longer appear.


## v0.9.5.1 backup recovery / long paths

Run `herdwp selftest` before any real deletion. The new
`Test-LongPathsAndBackupRecovery.ps1` fixture creates a path longer than 260
characters, checks SHA256 after directory copy and ZIP extraction, checks empty
directories and login token exclusion, tests numbered selections, and verifies
foreign/active/incomplete backup protections and failed safety backup handling.
The live regression adds a long upgrade asset and compares its SHA256 after
compressed restore and clone, then removes those sites with bulk cleanup.
Run `herdwp selftest -Full` separately for each database profile, not concurrently.
Then run `herdwp backups -Incomplete` and `herdwp prune -Incomplete -All -Preview`
against the real backup store. Review ownership and use interactive pruning.
Use backups -UnknownOwner and prune -UnknownOwner -All -Preview for pre-release
backups; confirm removal interactively. Fixtures verify legacy restore refusal,
ordinary prune protection and explicit unknown-owner removal.
The v0.9.5.1 Windows fixture and live suites must be executed on Windows PowerShell
5.1 before declaring the build stable.

## v0.9.6.1 setup smoke checks

From the checkout, run ` .\herdwp.cmd setup -Config "$env:TEMP\herdwp-setup-061.json"` (use a new filename each time). Confirm classic SQL ports are listed and manual entry works. Test invalid credentials then retry, choose an existing PHAR, and run doctor. To exercise the download, use a machine without a managed PHAR and type `DOWNLOAD`. Never bypass a failed checksum. Distribution fixtures test valid and invalid checksum text, mismatched file hashes and PATH discovery. Live Windows testing remains required.

## v0.9.7 documentation/distribution candidate

The developer verified v0.9.6.1 with 12/12 regression suites on each of Laragon and DBngin. Engine behavior, setup, installer and fixtures are unchanged; version/help metadata is updated. Run 11 fixture suites first, then follow the [managed release acceptance checklist](docs/ACCEPTANCE.md). The GitHub lifecycle is not yet verified.
