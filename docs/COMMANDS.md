# Command reference

Run `herdwp -h` for the authoritative CLI syntax. Site names are lowercase DNS labels; use short unique names (hyphens become underscores in database names). Quote paths containing spaces. In a PowerShell checkout use `./herdwp.cmd`.

| Command | Purpose |
|---|---|
| `herdwp` / `menu` | Interactive management |
| `herdwp setup -Config "path.json"` | New private configuration; refuses overwrite |
| `herdwp -v` / `--version` / `version` | Print version |
| `herdwp doctor` | Check environment, connection and selected SQL clients |
| `herdwp self-update -Check` / `self-update` | Managed stable release check/update |
| `herdwp self-update -AllowPrerelease` (optional `-Check`) | Opt in to preview releases for this invocation |
| `herdwp uninstall` | Managed application removal, retains user data |
| `herdwp demo [bundle]` | Create site with default or named bundle |
| `herdwp demo -Pick` | Choose a bundle |
| `herdwp demo -Finish` | Complete an existing local bundle installation, not project unpack |
| `herdwp list` / `bundles` | List site folders or bundles |
| `herdwp login demo` | Local HTTPS one-time admin login |
| `herdwp info demo` / `logs demo` | Inventory / debug log tail (may disclose secrets) |
| `herdwp backup demo -Compress` | Backup (optional compression) |
| `herdwp clone demo copy` | Backup and restore to new site |
| `herdwp restore "backup-folder" restored` | Restore to a new site; omit arguments for selection |
| `herdwp reset demo` | Backup then replace database, retaining files |
| `herdwp delete demo` | Confirm, backup and delete |
| `herdwp cleanup -Sites "demo,copy" -Preview` | Preview bulk deletion |
| `herdwp cleanup -All` | Confirm deletion of all eligible sites in current config |
| `herdwp backups [site]` | List backups |
| `herdwp backups -Orphaned` / `-Incomplete` / `-UnknownOwner` | Filter backup list |
| `herdwp prune` / `prune -All -Preview` | Select or preview orphan removal |
| `herdwp prune demo -Keep 2` | Keep two newest valid backups of a site |
| `herdwp prune demo -Pick` | Select backups of a site |
| `herdwp prune -Incomplete` / `prune -UnknownOwner` | Explicit recovery cleanup |
| `herdwp cache` / `cache prune -Preview` / `cache prune` | Inspect and prune cache |
| `herdwp cache warm [bundle]` / `cache warm -All` | Cache and pin bundle archives |
| `herdwp cache import "package.zip"` / `vault` | Pin exact archive / list and verify vault |
| `herdwp pack demo "project"` / `unpack "project" copy` | Capture/recreate a project |
| `herdwp update "project" -Preview` / `-Yes` | Inspect/refresh project lock |
| `herdwp validate "project"` / `matrix "project" -Preview` | Validate structure / show test matrix |
| `herdwp test "project" -AllowProjectTests -AllowPrerelease -Cleanup` | Test approved scripts across matrix |
| `herdwp sync "project" demo -Preview` / `-Yes` | One-way source replacement |
| `herdwp check "project" demo -AllowProjectTests` | Check existing site |
| `herdwp ssl status` / `ssl trust demo` / `ssl trust -All` / `ssl remove demo` | Manage local CA helper |
| `herdwp ssl check demo -Peer copy` | Check local HTTPS connectivity |
| `herdwp selftest` / `selftest -Full` | Fixture / live disposable regressions |
| `herdwp selftest -Full -Against "release" -Report "new.json"` | Compare release and write report |
| `herdwp config upgrade -Preview` / `config upgrade` | Review or add missing settings |

## Common options

- `-Config "path.json"`: choose database profile and private settings. `-Redact` / `-NoRedaction` affects display only.
- Creation: `-Title`, `-NoOpen`, `-Login`, `-WordPressVersion latest|beta|rc|VERSION`, `-WordPressLocale`, `-AllowPrerelease`, `-PhpVersion`. Install the selected PHP in Herd first.
- Downloads: `-OfflineCore`, `-OfflinePackages`, `-RefreshPackages`. Offline flags do not promise every operation is network-free.
- Packing: `-ManifestOnly`, `-IncludeArchives`, `-Portable`, `-IncludeSource "plugin:slug,theme:slug"`, `-VendorPackages`, `-WarmBundle`. Review rights before distributing source or archives.
- Unpacking: `-Locked`, `-Flexible`, `-Latest`. See [projects](../PROJECTS.md) for precise semantics.
- Deletion: `-Yes` skips ordinary confirmation, not safety backup. `-Purge` removes matching backups after successful deletion. Unknown-owner removal requires confirmation. `-Preview` is supported by specific commands, not every command.
- Testing: `-Report` requires a new path, `-UpgradeConfig` explicitly adds missing settings after successful checks. Do not run live suites concurrently.

Read [backup safety](BACKUPS.md) before destructive operations; [testing](../TESTING.md) covers development and CI.
