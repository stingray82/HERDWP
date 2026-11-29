# HerdWP agent instructions (v0.9)

HerdWP runs on native Windows with Laravel Herd (Free or Pro), WP-CLI PHAR and a local MySQL/MariaDB service. The user's private config is the source of credentials. Never read or copy its secrets into a Git repository, a manifest, a test report, or a prompt. Do not change global PHP or delete an existing site without explicit approval. Treat plugin code and project PHP tests as executable trusted code, not data. Do not run manifests or baseline releases from untrusted sources.

## Create a plugin's manifest

1. Inspect the actual repository and main plugin PHP header. Determine the real plugin directory slug and entry filename, runtime directories, minimum PHP/WordPress requirements, build dependencies and plugin dependencies. Do not infer directories that do not exist.
2. Write `herdwp.project.json` using `herdwp.project.schema.json` (shipped with HerdWP). Use `examples/plugin-project` as a complete runnable example. Set `source: "project"`, `sourcePath: "."` (or the relative plugin root), `version: "dev"`, and an explicit `sourceFiles` allowlist containing only runtime files. Include built assets or vendor dependencies if needed; HerdWP does not run npm/composer/build scripts. Never copy `.git`, environment files, credentials, SQL or private configuration.
3. Record WordPress version/locale, PHP version, database engine/version as advisory, and environment flags. Use `en_US` for beta/RC. Do not invent archive hashes: locked external packages need actual verified SHA-256 values, obtained by packing a known install or resolving a lock with `herdwp update`. Use `-Latest` explicitly for floating dependencies. Private replacement paths belong in private config only.
4. Add `testing.matrix.wordpress` (e.g. `latest`, `beta`, `rc`, or exact versions) and `testing.matrix.php` (installed PHP major.minor versions). Matrix cases are the Cartesian product. There is a configurable cap (12 by default). Beta/RC selects highest published release of that type, which may be historical. Specify exact versions for reproducibility.
5. Add `testing.checks` from the schema. To test actual behavior, write a project-local PHP script (e.g. `tests/smoke.php`) that uses the real public plugin API, checks expected results, and calls `WP_CLI::error()` on a failed assertion and `WP_CLI::success()` on success. Declare its relative path in `testing.scripts`; scripts are not copied into the live plugin unless separately allowlisted. They run only with explicit `-AllowProjectTests`, and execute as local code with full WordPress access. Avoid external traffic, real emails, production endpoints and personal data. Built-in smoke tests are not proof of full compatibility.
6. Validate before provisioning: `herdwp validate "."` then `herdwp matrix "." -Preview`. Validation is structural; actual package resolution occurs during unpack.

## Run and iterate

Run in CMD or PowerShell with the HerdWP command on PATH. Use a new local DNS-label name. Example:

```cmd
herdwp unpack "." agentdemo -NoOpen
herdwp check "." agentdemo -AllowProjectTests
herdwp sync "." agentdemo -Preview
herdwp sync "." agentdemo -Yes
herdwp check "." agentdemo -AllowProjectTests
herdwp info agentdemo
herdwp logs agentdemo
```

`sync` is one-way from the repo into the specified installed project package directories; it replaces those directories, so uncommitted changes made in the installed copy will be lost. No database or unrelated plugins are synced. The source repository is not modified. Do not use sync on a site you do not own.

For a matrix, use a **new** report path on each invocation:

```cmd
herdwp test "." -AllowPrerelease -AllowProjectTests -Report "matrix-report.json"
```

Add `-Cleanup` only when authorized to delete successful, disposable matrix sites. Failed and partially provisioned cases are retained for investigation. Each case has a random `hwp-test-...` site/database name. `-PhpVersion` and `-WordPressVersion` narrow the matrix; `-Latest` and `-Flexible` explicitly override dependency mode. Use `-Config` for a separate database service; database matrices are not yet automated. Check command exit codes: 0 is success, nonzero is failure. JSON reports have `format`, `kind`, overall `status`, and `results` entries with `status`, `phase`, site name and requested/actual versions. They omit raw logs and credentials. Missing report means the run failed before reporting; inspect console output. A pass means only the checks declared were executed successfully. `herdwp logs` may contain sensitive information: review locally and share only sanitized excerpts.

For an intentional disposable-site removal, use `herdwp delete agentdemo -Purge` after permission; normal `delete` retains a backup. Do not delete the user's ordinary sites. Keep repository and project manifest under source control; keep local credentials, backups and reports private.

## Test HerdWP itself

`herdwp selftest` parses all PowerShell scripts and runs every `tests/Test-*.ps1` in a fresh Windows PowerShell process, without requiring Herd or configuration. `herdwp selftest -Against "D:\Releases\HerdWP-v0.8"` runs both extracted release directories' fixture suites. Only compare trusted release directories. `-Full` adds isolated live regression scenarios against the same local database service; see TESTING.md. `-UpgradeConfig` adds missing optional config fields only after all tests pass, keeping the exact old config as a local backup. Test in Windows PowerShell 5.1 before declaring a release stable. Never invent a test result; report any untested live or platform-specific behavior.

Local HTTPS: v0.9.3 installs a managed local-only MU plugin by default. For existing sites run `herdwp ssl trust <site>` and verify `herdwp ssl check <source> -Peer <target>`. Do not disable TLS verification or copy a CA private key. Requests to local peers do not automatically follow redirects; use a fresh verified request for the next URL. This covers WordPress HTTP API calls only.

Bulk cleanup (v0.9.4): use `herdwp cleanup -Sites "site-a,site-b" -Preview`
then, with explicit user approval for those names, `herdwp cleanup -Sites
"site-a,site-b" -Yes`. Safety backups are retained unless `-Purge` is explicitly
requested. Never use `-All` in autonomous development runs. Match the database
configuration/port used to provision the sites. On partial failure, inspect
rather than retry blindly. Configuration JSON must have unique keys, ignoring
case. `doctor` reports the actual resolved SQL client and dump executable.


### Backup resilience (v0.9.5.1)
- Use CopySafeTree / RemoveSafeTree / GetSafeTree for managed recursive trees;
  long-paths.cs uses Windows extended-length local paths and refuses reparse points.
- MakeBackup must commit manifest.json only after dump, copy and optional ZIP
  verification succeed. Never bypass the safety backup for -Purge.
- Backup pruning is scoped to known DB endpoint/root ownership. Never infer ownership from saved config. Unknown-owner backups are not
  restorable and require explicit confirmed cleanup. Incomplete cleanup is explicit;
  unknown-owner incomplete items require interactive confirmation, active and
  foreign items are not deletable. Keep caches and vault separate.
- Shared SelectNumberedItems handles ranges and all; restore requires one item.
- Run the long-path fixture and full live regression separately on each DB profile.
