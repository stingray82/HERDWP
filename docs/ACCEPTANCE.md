# Manual installation smoke checks

The v0.9.6.1 baseline passed 12/12 suites on each of Laragon and DBngin, and v0.9.7 fixture checks passed. Managed distribution was removed in v0.9.9; the setup wizard and core engine remain.

For users who want to verify a fresh checkout, install Herd and start a local MySQL service, then run:

```powershell
.\herdwp.cmd --version
.\herdwp.cmd setup
.\herdwp.cmd doctor
.\herdwp.cmd selftest
```

Use a disposable environment for optional `selftest -Full` and site creation. Keep credentials outside Git. Update manually using Git or a fresh extracted folder; no automatic installer or updater is provided. Review the [security notes](SECURITY-REVIEW.md) before use.
