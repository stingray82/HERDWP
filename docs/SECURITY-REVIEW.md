# Static security review — v0.9.7

Scope: inspected the v0.9.6.1 archive used as the build baseline, including CLI dispatch, setup/install scripts, database helper, local source mapping, backup ownership/deletion, long-path ZIP helper, local HTTPS and login templates, distribution fixtures and public file inventory. This is a targeted static review, not a penetration test or exhaustive formal audit. This is a historical review of the stated baseline; managed distribution was removed in v0.9.9.

| Area | Observed safeguards | Residual risk / validation |
|---|---|---|
| Database | loopback only, validated generated database name, existing DB creation refused, site URL and endpoint checks | Root or broad grants can affect other databases; SQL option files and local tools are trusted. Test only with local services. |
| Backup/delete | mandatory safety backup even on purge, rechecks site after backup, owner filtering, reparse point checks | Not atomic across file/DB/NGINX operations; concurrent mutation can race checks. Do not edit or run destructive commands concurrently. |
| ZIP and paths | backup helper validates path components and duplicate entries, checks ZIP content hashes; local mirror rejects traversal and overlaps | Not a sandbox for untrusted archives; WP-CLI uses separate extraction mechanisms. Trusted archives only; exercise malformed archives in a disposable environment. |
| Credentials | masked setup input; database helper receives JSON over stdin; dump/import use scoped MYSQL_PWD | Config/SQL/files plaintext, WP-CLI provisioning passes passwords in process arguments. Local processes and logs may expose them. Never reuse production credentials. |
| Download | official pinned WP-CLI version SHA512 | Hashes from same publisher/channel are not independent signatures. Package activation executes code. |
| HTTPS | local environment/TLD restriction, public CA only, TLS verification enabled and redirects disabled for local trust | CA and local DNS are trusted; custom HTTP clients are not covered. Not safe for exposed or production services. |
| Login | short-lived hashed token, local HTTPS/loopback checks, exclusive claim, admin capability check, token files excluded from backup | Token URL can appear in local browser history or access logs; do not tunnel sites. Unused expired token files may need removal. |
| Project scripts | explicit AllowProjectTests gate; source paths checked | Installing/activating a plugin already executes PHP even without test permission. Trust source and bundles; do not use as a sandbox. |
| Public repository | no private config or binary package in release inventory; ignore patterns and manual staging review | Ignore patterns cannot protect already tracked files or arbitrary filenames. Inspect Git history and rotate leaked credentials. |

No specific private user path or credential matching the targeted scan was found in the source archive. Example paths, placeholder credentials, and simulated private-key text in fixtures are intentional. This is not proof of absence of secrets. No vendored third-party runtime binaries are included; author provenance and license approval remain owner responsibilities. See [third-party notices](../THIRD-PARTY.md).

Suggested ongoing review: review the trusted-local-only model and credential exposure with the owner; verify CI and release provenance. Consider independent signing and stronger credential handling in future if the project expands beyond trusted local development. No claim of security certification is made.
