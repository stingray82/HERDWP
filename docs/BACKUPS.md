# Backup and recovery

Backups contain full site files and SQL, including credentials and data. Store them privately outside every web root. Stop editing during backup; this is not an atomic filesystem/database snapshot or a production disaster recovery solution. Copy important backups to another safe location and test restoration.

```powershell
herdwp backup demo -Compress
herdwp backups demo
herdwp restore "C:\Private\backups\demo-..." restored
herdwp clone demo demo-copy
```

Restore creates a new site; it does not overwrite existing sites or databases. Use a trusted complete backup with explicit ownership metadata; prerelease backups without metadata cannot be restored. Existing site users/passwords are retained on clone/restore. Project manifests are not backups of data or uploads.

Deletion requires a successful safety backup, even with `-Purge`. `-Yes` only skips ordinary confirmation. `-Purge` then removes valid associated backups for the selected profile; use it only for disposable data. `cleanup -All -Preview` lists eligible sites; verify the database endpoint. Select numbers/ranges (e.g. `1,3,5-8`) or `all` interactively. Blank cancels.

| Status | Meaning |
|---|---|
| Present | Complete backup of a site folder in this profile |
| Orphaned | Complete backup, no site folder in current Herd root |
| Incomplete | Failed/interrupted backup, not restorable |
| Other configuration | Ownership differs; protected from current-profile pruning |
| Unknown owner | Missing ownership metadata; explicit confirmation required |

```powershell
herdwp prune -All -Preview
herdwp prune demo -Keep 2
herdwp backups -Incomplete
herdwp prune -Incomplete -All -Preview
herdwp prune -Incomplete
herdwp backups -UnknownOwner
herdwp prune -UnknownOwner
```

Unknown ownership is never inferred from old config files; `-Yes` cannot bypass its confirmation. Active backups are protected. Never edit backup manifests to defeat ownership checks. If a failed operation reports a partial site or database, inspect the folder and database separately before retrying. Avoid concurrent destructive operations. See [security](../SECURITY.md).
