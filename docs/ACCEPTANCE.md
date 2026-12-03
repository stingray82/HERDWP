# Release acceptance — v0.9.8

Baseline: v0.9.6.1 passed both full live suites (12/12 each); v0.9.7 fixture checks passed. This candidate changes only distribution selection, version reporting, related fixtures and documentation. Managed GitHub lifecycle remains to be verified.

## A. Checkout check (fast)

```powershell
cd D:\Git\HERDWP
.\herdwp.cmd --version
.\herdwp.cmd -h
.\herdwp.cmd selftest
```

Expect v0.9.8 and 11 fixture suites. Check source diff and publish only reviewed files. CI must pass on Windows. Repeat full live regression on each database provider sequentially before stable release; run on the managed installation if possible to cover both the package and engine. Keep private configs external.

## B. Publish prereleases

Publish the verified v0.9.7 and v0.9.8 ZIP/checksum pairs against their matching commits as GitHub prereleases. See [release instructions](../RELEASING.md). Use a disposable Windows VM or separate test user with Herd and DBngin installed; no production data. Do not copy credentials into the repo. This is important because the installer replaces the managed bin directory. Use a fresh managed installation and a test-only configuration.

## C. Managed installation and explicit prerelease upgrade

From a trusted checkout containing the installer, run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Version v0.9.7
```

Use the setup wizard, including `DOWNLOAD` on a machine without the managed PHAR. Confirm that the managed path exists and a fresh terminal finds it. To avoid an earlier PATH installation, call it explicitly:

```powershell
$bin = "$env:LOCALAPPDATA\HerdWP\bin"
& "$bin\herdwp.cmd" --version
& "$bin\herdwp.cmd" doctor
& "$bin\herdwp.cmd" acceptance-demo -NoOpen
& "$bin\herdwp.cmd" backup acceptance-demo
```

Record the private config file hash and backup identifiers. Keep a separate test record of the site and database. Upgrade using the **explicit tag**, because the existing self-update command only selects stable releases:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Version v0.9.8 -SkipSetup
& "$bin\herdwp.cmd" --version
& "$bin\herdwp.cmd" doctor
& "$bin\herdwp.cmd" selftest
```

Confirm config hash, existing site, database and backup unchanged. From v0.9.8 run `herdwp self-update -Check -AllowPrerelease` and `herdwp self-update -AllowPrerelease` (expect already installed if v0.9.8 is newest). This exercises selection, not a second actual version replacement. A later preview or stable release is required to exercise a version-changing self-update from v0.9.8. Validate a second site creation and backup/restore. On an isolated environment also test invalid release/checksum handling and refusal of unmanaged bin (do not modify public release assets). Verify that stable-only update refuses or reports no release if none exists. The actual `self-update` stable upgrade must still be tested with a suitable stable release sequence before claiming it works; prerelease upgrade exercises the installer replacement path, not stable selection.

## D. Uninstall and reinstall

```powershell
& "$bin\herdwp.cmd" uninstall
```

Confirm `UNINSTALL`, verify managed bin and its user PATH entry are gone, and that config, WP-CLI PHAR, sites, databases, backups and vault remain. Reinstall v0.9.8 with `-Version v0.9.8 -SkipSetup`, verify doctor and existing site, then delete only the disposable sites. Retain backups unless explicitly disposable.

## E. Stable release gates

- [ ] Owner confirms MIT notice and code provenance; third-party packages reviewed.
- [ ] Source and history reviewed for secrets; rotate anything accidentally exposed.
- [ ] GitHub Windows fixture workflow passes on actual commit.
- [ ] Explicit prerelease installation, replacement, uninstall and reinstall pass.
- [ ] Fresh Windows environment setup and both database provider regressions pass.
- [ ] Review [static security assessment](SECURITY-REVIEW.md), resolve or accept residual risks.
- [ ] Stable release selection and actual self-update validated; document any limitations.
- [ ] Verify uploaded SHA256 and archive content against tagged source, then mark v1.0.0 stable.

Do not promote a candidate solely because previous engine regressions passed.
