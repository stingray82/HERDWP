# Configuration reference

Use `herdwp setup` or copy [herdwp.conf.example.json](../herdwp.conf.example.json) to a private location and edit it. The lookup order is explicit `-Config`, `HERDWP_CONFIG`, `%LOCALAPPDATA%\HerdWP\herdwp.conf.json`, then an adjacent `herdwp.conf.json`. Relative paths resolve against the selected JSON file unless a setting explicitly describes another base. Environment variables in paths expand. Duplicate keys are rejected. The example uses placeholders, not usable credentials.

| Setting | Meaning |
|---|---|
| `herdRoot`, `tld` | Existing parked folder and local domain suffix |
| `wpCliPhar` | Trusted WP-CLI PHAR path |
| `database.host`, `.port`, `.user`, `.password` | Local SQL endpoint (`127.0.0.1` only) and credentials |
| `admin.user`, `.password`, `.email` | New-site local WordPress admin credentials |
| `wordpressVersion`, `locale`, `tablePrefix` | Core selection, locale, table prefix |
| `https`, `debug`, `cleanContent`, `openBrowser` | New-site behavior; debug logs may expose secrets |
| `autoLogin` | Opt-in one-time HTTPS login |
| `phpVersion` | Optional Herd PHP isolation version |
| `bundleDirectory`, `defaultBundle` | Bundle location and default name |
| `cacheDirectory`, `packageCacheDirectory` | Core and package caches |
| `packageVaultDirectory` | Exact archive store, separate from ordinary cache pruning |
| `backupDirectory`, `compressBackups` | Private backup storage and optional compression |
| `mysqlPath`, `mysqldumpPath` | Explicit SQL client paths; blank enables discovery |
| `localHttps.trustHerdCA`, `.caCertificate` | Local WordPress HTTPS helper; public CA only |
| `outputRedaction.enabled`, `.replacements` | Display masking; literal `find`/`replace` entries |
| `localPackageSources.enabled`, `.fallbackToRemote`, `.mappings` | Read-only HTTPS package mirrors; mappings use `urlPrefix`, `localDirectory`, optional `fileQueryParameter` |
| `projects.defaultPackMode`, `.defaultUnpackMode` | `manifest`/`archives`/`portable`; `locked`/`flexible`/`latest` |
| `projects.generateGitignore`, `.privatePackages` | Project ignore generation; private archive lookup by package identity |
| `testing.checks`, `.maxEnvironments`, `.cleanupOnSuccess` | Default test checks, matrix limit, cleanup behavior |

## Multiple SQL providers

Copy your private configuration outside the repo and change the port. For example, profile A on port 3306 and profile B on 3309 can coexist. Use unique site names even across profiles; they share the Herd folder. SQL executables are discovered from the configured listening process, then PATH, then unambiguous DBngin fallback; explicitly configured paths take priority. Verify doctor output before making changes.

```powershell
herdwp doctor -Config "C:\Private\herdwp-dbngin.json"
herdwp cleanup -All -Preview -Config "C:\Private\herdwp-dbngin.json"
```

Changing the config does not migrate existing site databases. New backups record ownership. Keep the same profile for operations on those sites.

Keep custom bundle files outside the managed `bin` directory: updates replace that entire directory. Point `bundleDirectory` to your private bundle directory. The default setup uses shipped bundles. Keep config, vault, backup and cache directories outside web roots and do not overlap them. Use user-only filesystem permissions. Configuration and WordPress files contain plaintext passwords; do not reuse production passwords. `config upgrade -Preview` is non-writing; actual upgrade keeps a copy of the old config containing the same secrets.
