# Release process

Repository: https://github.com/stingray82/HERDWP

HerdWP is distributed as source. Commit reviewed files and push to GitHub. A separate release is optional. If publishing a ZIP, use a fresh archive of the reviewed source and optionally publish its SHA256 digest. Do not replace historical release assets. Keep private configuration, local packages, credentials and backups out of Git and release archives. Run `herdwp.cmd selftest` when validating changes. See [acceptance](docs/ACCEPTANCE.md) for manual smoke checks.
