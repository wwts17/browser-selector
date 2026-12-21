# Security policy

Security fixes target the latest release. Check [Releases](https://github.com/wwts17/browser-selector/releases) for updates.

## Reporting a vulnerability

Use [private vulnerability reporting](https://github.com/wwts17/browser-selector/security/advisories/new) when available. If the form is unavailable, open a public issue asking the maintainer to enable private reporting. Leave sensitive details out of the issue.

Include the app version, macOS version, relevant browser version and a minimal reproduction using synthetic data. Remove private URLs, account information, credentials and local paths from logs or screenshots. Never attach a personal bookmark export, browser profile, `Local State` or application settings file.

## Distribution

The public ZIP is built on GitHub Actions. It contains an ad hoc signed app without Developer ID notarization. The accompanying checksum detects file corruption. It does not independently authenticate the publisher.
