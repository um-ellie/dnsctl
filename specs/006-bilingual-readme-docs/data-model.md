# Data Model: Bilingual Documentation Suite

**Feature**: `006-bilingual-readme-docs` | **Date**: 2026-12-16

## Documentation Entities

### 1. Root Landing Page (`README.md`, `README.fa.md`)
- **Target Read Time**: ~2 minutes (~300–500 words)
- **Required Sections**:
  1. Top language switcher (`English` | `فارسی`)
  2. Project title & one-line description
  3. Key features (concise bullet list)
  4. Requirements (Linux & Windows)
  5. Quick install (unified one-liner + local clone)
  6. Basic usage (`dns-set`, `dns-on`, `dns-status`, `dns-off`, `dnsctl presets`)
  7. Uninstall (Linux & Windows)
  8. Links to detailed docs (`docs/linux*.md`, `docs/windows*.md`)
  9. License note (no license file present)

### 2. Detailed Platform Guide (`docs/linux*.md`, `docs/windows*.md`)
- **Required Sections**:
  1. Top language switcher
  2. Overview & step-by-step execution flow (per command & installer/uninstaller)
  3. Commands, flags, presets, environment variables, and exit codes
  4. File & directory impact table (`Path`, `Action`, `Purpose`, `When`)
  5. OS changes & privilege requirements (`root`/`sudo` vs unprivileged, `PATH`, `DnsClient`, `openresolv`/`NetworkManager`/`systemd-resolved`)
  6. Reboot persistence, backup/snapshot mechanism & manual reversion steps
  7. Troubleshooting table mapped strictly to actual exit codes and error messages
