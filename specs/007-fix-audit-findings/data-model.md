# Data Model: Fix Audit Findings

**Feature**: `007-fix-audit-findings` | **Date**: 2026-12-16

## Updated Cleanup Targets

- **Linux Uninstaller (`linux/uninstall.sh`)**:
  - `$BIN_DIR/{dnsctl,dns-on,dns-off,dns-set,dns-status}`
  - `${ROOT}/etc/dnsctl.conf`
  - `${ROOT}/run/dnsctl.lock`
  - `${ROOT}/run/dnsctl.resolved.state`
- **Windows Uninstaller (`windows/uninstall.ps1`)**:
  - `%LocalAppData%\dnsctl`
  - `%ProgramData%\dnsctl` (verified post-removal; warns clearly if still present)
- **License**: `LICENSE` (MIT License) linked from `README.md` and `README.fa.md`.
