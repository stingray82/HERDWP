# Quick start — Windows

1. Install and start Laravel Herd Free. Park an existing folder, normally `%USERPROFILE%\Herd`, and make sure `herd` and `php` work in a new terminal.
2. Install a local MySQL service (DBngin is a convenient free option). Start it and note its SQL port and login. Bind it to loopback; use a unique local password where practical. HerdWP does not install the database server.
3. Install HerdWP using the instructions in [README](../README.md). Until v1.0, use the source checkout or an explicitly selected prerelease as described in [acceptance](ACCEPTANCE.md). Open a new terminal. In a checkout use `./herdwp.cmd` in place of `herdwp`.
4. Run `herdwp setup` if configuration does not exist. Select a SQL service, enter local-only WordPress administrator credentials, select an existing trusted WP-CLI PHAR or type `DOWNLOAD`, and accept diagnostics.
5. Create a disposable site:

```powershell
herdwp --version
herdwp doctor
herdwp bundles
herdwp firstdemo -NoOpen
herdwp list
```

Visit `https://firstdemo.test` (or your configured TLD) and sign in with the credentials you chose. HTTPS depends on Herd's certificate configuration. The default bundle installs a WordPress.org theme and Query Monitor. Internet access is required for initial downloads.

```powershell
herdwp backup firstdemo -Compress
herdwp clone firstdemo firstcopy
herdwp cleanup -Sites "firstdemo,firstcopy" -Preview
herdwp cleanup -Sites "firstdemo,firstcopy"
```

Confirm only the disposable sites; ordinary deletion retains safety backups. Use `herdwp backups` and review `herdwp prune -All -Preview` before removing orphaned backups. Never use `-Purge` for data you want to keep.

Keep your configuration, custom bundles and backups outside Git and outside all web roots. See [configuration](CONFIGURATION.md), [commands](COMMANDS.md), and [troubleshooting](TROUBLESHOOTING.md).
