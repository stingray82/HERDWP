# Security policy

HerdWP is intended for trusted local Windows development, not production or public hosting. Bind the database to loopback. Do not expose or tunnel local sites while using one-time login. Install only trusted packages and project source. Do not use administrator privileges unless another prerequisite explicitly requires them.

Configuration, backups, SQL, cached packages, browser login URLs and logs may contain secrets. Configurations use plaintext local credentials; some WP-CLI arguments may be visible to local processes. Do not reuse production passwords. Keep these files outside Git, web roots and the application directory. Redaction is best effort, not a security boundary. Stop editing during backups; do not run destructive commands concurrently.

Report vulnerabilities privately through [GitHub security](https://github.com/stingray82/HERDWP/security) if private reporting is enabled. If unavailable, ask the maintainer for a private channel without disclosing vulnerability details publicly. Do not include real credentials or customer data. Before 1.0 there is no supported stable release or guaranteed prerelease compatibility.

Release checksums verify integrity against published assets, not independent publisher authenticity. Inspect scripts before running them. See [static review](docs/SECURITY-REVIEW.md) for scope and limitations and [acceptance](docs/ACCEPTANCE.md) for pending tests.
