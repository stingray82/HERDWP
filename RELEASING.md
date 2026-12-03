# Release process

Repository: https://github.com/stingray82/HERDWP

Release assets must be named `HerdWP-vX.Y.Z.zip` and `HerdWP-vX.Y.Z.zip.sha256`. Archive contents start at the application root. Keep ZIPs as GitHub Release assets, not tracked source. The checksum file begins with the SHA-256 hex digest. Publish development candidates as prereleases; only stable versions are selected automatically.

The command below is illustrative: replace `<verified-commit>` with the actual commit SHA and asset paths with real paths.

Before committing, inspect `git status --short` and `git diff --cached`; do not commit credentials, private config variants, archives or local commercial packages. Run `herdwp.cmd selftest`, then each live regression sequentially. The GitHub Windows fixture workflow should pass before publishing.

Example for an authenticated GitHub CLI, after committing and pushing the candidate source:

```powershell
gh release create v0.9.8 C:\path\HerdWP-v0.9.8.zip C:\path\HerdWP-v0.9.8.zip.sha256 --repo stingray82/HERDWP --target <verified-commit> --prerelease --title "HerdWP v0.9.8" --notes "Update acceptance candidate"
```

Use the actual source commit/tag, not an unrelated branch tip. Never replace assets for a published version; increment the version instead. Test managed install, update, uninstall and config retention on a disposable Windows machine before stable release. In a checkout run `.\herdwp.cmd` to avoid an older PATH entry.

See [release acceptance](docs/ACCEPTANCE.md) for the explicit prerelease install and update sequence. The current installer accepts a numeric tag such as v0.9.7, not a suffix such as -rc.1. Mark candidates as prereleases in GitHub. The managed self-update command selects stable releases by default. Starting with v0.9.8, `-AllowPrerelease` opts into previews for the current invocation. The v0.9.7 updater cannot select a preview; use its installer with an explicit tag for the first upgrade.
