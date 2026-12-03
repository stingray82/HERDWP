# Changelog

## v0.9.9 (manual source distribution)

- Remove remote installer, application self-update and managed uninstall.
- Retain local setup wizard, verified WP-CLI download and core development functionality.
- Simplify documentation for manual source installation and updates.

## v0.9.8 (update acceptance prerelease)

- Explicit `self-update -AllowPrerelease` opt-in, including `-Check`; stable remains the default.
- Select the highest numeric published release on opt-in; exclude drafts and unsupported tags.
- Add release selection fixtures and update acceptance instructions.
- No changes to WordPress provisioning, database, backup or project engines.

## v0.9.7 (prerelease candidate)

- Add current user guides, contribution and security policies, and release acceptance checklist.
- Record static security review scope and residual risks.
- Add least-privilege permissions and time limit to the Windows fixture workflow.
- No engine, installer, setup or fixture behavior changes; only the engine help banner and version metadata change.
- Baseline v0.9.6.1 verified by the developer: 12/12 suites on each of Laragon MySQL 8.4.3 and DBngin MySQL 9.7.1, including a successful official WP-CLI download and setup.

## v0.9.6.1 (development candidate)

- Read WP-CLI checksum from a downloaded text file and fail closed on invalid or mismatched digests.
- Discover existing PHAR files, offer retries and optional diagnostics.
- List numbered local classic SQL listeners using a bounded protocol probe; retain manual port entry.
- Extend distribution fixtures for checksum parsing, mismatch rejection and PHAR discovery.

## v0.9.6 (development candidate)

- Add version reporting and stricter command-line binding.
- Add first-run setup with local database detection and connection check.
- Add GitHub release installation, checksum checking, managed update and uninstall.
- Preserve existing configuration discovery and source checkout operation.
- Add release instructions and public-facing README.

## v0.9.5.1

- Verified by the developer: all 11 regression suites passed with Laragon MySQL 8.4.3 and DBngin MySQL 9.7.1.
- Windows extended-length backup paths, incomplete backup cleanup, explicit ownership metadata and safe pruning.
