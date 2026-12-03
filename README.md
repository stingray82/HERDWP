# HerdWP

Native Windows WordPress development toolkit powered by Laravel Herd.

**Status:** v0.9.9 source distribution; provided as-is for local development.

## Requirements

- Windows with Windows PowerShell 5.1.
- [Laravel Herd](https://herd.laravel.com/) with PHP and a parked folder.
- Local MySQL service: [DBngin](https://dbngin.com/) or Laragon passed all 12 v0.9.6.1 regression suites on Windows PowerShell 5.1 (MySQL 9.7.1 and 8.4.3 respectively). Other providers require testing.
- WP-CLI (setup can download version 2.12.0 with its published SHA-512 checksum).

## Run from source

Clone the repository or download and extract the source ZIP to a folder of your choice. Open PowerShell in that folder. Keep configuration outside Git.

```powershell
.\herdwp.cmd --version
.\herdwp.cmd selftest
.\herdwp.cmd setup
.\herdwp.cmd doctor
.\herdwp.cmd demo -NoOpen
```

If you already have a configuration, skip setup and specify `-Config` or set `HERDWP_CONFIG` to its absolute path. The default per-user configuration is `%LOCALAPPDATA%\HerdWP\herdwp.conf.json`. Existing adjacent configuration is still supported when no per-user file is found. Setup lists detected classic SQL ports (manual port entry is always available), discovers existing PHAR files on PATH, and allows retrying database, administrator and WP-CLI selection. Type `DOWNLOAD` to test the verified official PHAR download. Setup offers to run doctor after writing configuration.

## Manual updates and removal

Use Git pull in a checkout, or extract the newer ZIP into a fresh application folder. Keep private configuration, custom bundles, backups and caches outside the application directory. Optionally add the application folder to your user PATH yourself. To remove the application, remove that folder and its PATH entry; leave sites, databases, configuration and backups untouched. There is no remote installer or automatic application updater.

## Documentation

- [Quick start](docs/QUICKSTART.md)
- [Command reference](docs/COMMANDS.md)
- [Configuration reference](docs/CONFIGURATION.md)
- [Bundles](docs/BUNDLES.md)
- [Backup and recovery](docs/BACKUPS.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Detailed historical reference](README.txt)
- [Projects and portability](PROJECTS.md)
- [Testing and regressions](TESTING.md)
- [Release process](RELEASING.md)
- [Security](SECURITY.md)

See the included MIT licence; third-party software has its own terms. See [third-party notices](THIRD-PARTY.md), [contributing](CONTRIBUTING.md) and the [release acceptance checklist](docs/ACCEPTANCE.md).
