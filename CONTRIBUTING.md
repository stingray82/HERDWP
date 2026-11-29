# Contributing

Report reproducible issues with the HerdWP version, Windows and PHP versions, database provider and sanitized diagnostics. Use private vulnerability reporting for security concerns. No private config, keys, customer data, commercial archives or tokenized URLs in issues or commits.

Fork and create a focused branch. Follow the existing Windows PowerShell 5.1 style and retain local-only safety checks. Read [AGENTS.md](AGENTS.md), [TESTING.md](TESTING.md) and [security](SECURITY.md). Run `./herdwp.cmd selftest` from the checkout, add fixtures for behavioral changes, and run live regression only on a disposable local environment. Avoid concurrent live tests. Document changes and compatibility impacts. Submit a PR with reproduction steps and test results; don't commit built ZIPs. Contributions are expected to be licensed under the project's MIT licence once confirmed by the maintainer.
