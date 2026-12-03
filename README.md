# HerdWP

Native Windows WordPress development toolkit powered by Laravel Herd.

**Status:** v0.9.8 development candidate; not yet a public stable release.

## Requirements

- Windows with Windows PowerShell 5.1.
- [Laravel Herd](https://herd.laravel.com/) with PHP and a parked folder.
- Local MySQL service: [DBngin](https://dbngin.com/) or Laragon passed all 12 v0.9.6.1 regression suites on Windows PowerShell 5.1 (MySQL 9.7.1 and 8.4.3 respectively). Other providers require testing.
- WP-CLI (setup can download version 2.12.0 with its published SHA-512 checksum).

## Run from source

Open PowerShell in your Git checkout. Keep configuration outside Git.

```powershell
.\herdwp.cmd --version
.\herdwp.cmd selftest
.\herdwp.cmd setup
.\herdwp.cmd doctor
.\herdwp.cmd demo -NoOpen
```

If you already have a configuration, skip setup and specify `-Config` or set `HERDWP_CONFIG` to its absolute path. The default per-user configuration is `%LOCALAPPDATA%\HerdWP\herdwp.conf.json`. Existing adjacent configuration is still supported when no per-user file is found. Setup lists detected classic SQL ports (manual port entry is always available), discovers existing PHAR files on PATH, and allows retrying database, administrator and WP-CLI selection. Type `DOWNLOAD` to test the verified official PHAR download. Setup offers to run doctor after writing configuration.

## Managed installation (after release assets are published)

The installer installs into `%LOCALAPPDATA%\HerdWP\bin`, adds the directory to your user PATH, and starts setup if no private configuration exists. It does not install Herd or a database service. Open a fresh terminal afterwards.

Inspect the script before executing it:

```powershell
Invoke-WebRequest -UseBasicParsing https://raw.githubusercontent.com/stingray82/HERDWP/main/install.ps1 -OutFile "$env:TEMP\herdwp-install.ps1"
notepad "$env:TEMP\herdwp-install.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\herdwp-install.ps1"
```

For a trusted stable release, the compact alternative is:

```powershell
irm https://raw.githubusercontent.com/stingray82/HERDWP/main/install.ps1 | iex
```

For testing an explicitly published prerelease, use the downloaded or checkout installer with `-Version v0.9.7 -SkipSetup`. The default installer selects the latest stable release, not prereleases. Checksums detect mismatches but are not independent signatures.

Managed installations support `herdwp self-update -Check`, `herdwp self-update` and `herdwp uninstall`. Starting with v0.9.8, add `-AllowPrerelease` to self-update or its check to opt into published previews for that invocation only. The latter retains configuration, tools, sites, databases and backups. Source checkouts update through Git instead. Never keep private files in managed `bin`.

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

HerdWP is distributed with a proposed MIT licence; owner approval and provenance confirmation are release gates. See [third-party notices](THIRD-PARTY.md), [contributing](CONTRIBUTING.md) and the [release acceptance checklist](docs/ACCEPTANCE.md).
