# Troubleshooting

| Symptom | What to check |
|---|---|
| Old version appears | `where.exe herdwp`; use `./herdwp.cmd --version` in checkout or full managed path. Open a new terminal after PATH changes. |
| Missing Herd/PHP | Start Herd, park the configured folder and open a new terminal; run `herdwp doctor`. |
| Database connection fails | Check the service is running, classic SQL port, credentials and loopback bind. Use manual port entry if setup detection fails. |
| Wrong SQL client | Inspect doctor discovery method and set explicit matching `mysqlPath`/`mysqldumpPath` if needed. |
| WP-CLI checksum mismatch | Do not bypass it; retry official download or select an existing trusted PHAR. If a managed PHAR already exists, select it or explicitly move it aside before downloading again. |
| Private config already exists | Use another `-Config` path for testing; `config upgrade -Preview` for existing settings. |
| No latest release | Development candidates are prereleases; use `install.ps1 -Version v0.9.7` only after that tag's assets are published. |
| Site/database exists | Choose another name. Do not drop a database without confirming ownership. `-Finish` only completes normal bundle installs. |
| HTTPS/cURL certificate errors | Verify public Herd CA exists; run `ssl status` and `ssl trust site`. Local trust is limited to WordPress HTTP API on configured local TLD; do not disable TLS verification. |
| Backup fails | Stop editing; check disk space, access rights, linked files and SQL client. Keep source intact; use `backups -Incomplete` and preview before removing partials. |
| Wrong-profile cleanup refusal | Use the original profile; do not change database settings merely to bypass validation. |
| Long core extraction path | Use a shorter cache root and site name. Extended-length backup support does not make every external tool long-path capable. |
| Self-update refused | Source checkouts update through Git; managed install must be in its marked directory. |

For issue reports include version, Windows/PowerShell versions, database provider and versions, reproduction steps and relevant sanitized diagnostics. Remove passwords, URLs with tokens, personal paths and customer data. Logs and redaction are not guaranteed secret-free.
