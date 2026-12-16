# Research & Design Decisions: Fix Audit Findings

**Feature**: `007-fix-audit-findings` | **Date**: 2026-12-16

## 1. Linux Uninstaller Runtime Cleanup (`linux/uninstall.sh`)
- **Decision**: Extract a small helper `remove_privileged_file()` in `linux/uninstall.sh` that removes a target file directly if its parent directory is writable, or via `sudo rm -f` if `sudo` is installed. Apply it to `/etc/dnsctl.conf`, `/run/dnsctl.lock`, and `/run/dnsctl.resolved.state`.
- **Rationale**: Eliminates duplicated `if [ -w ... ]; elif sudo ...` blocks and ensures zero leftover runtime files in `/run`.

## 2. Windows Uninstaller Data Directory Verification (`windows/uninstall.ps1`)
- **Decision**: In `windows/uninstall.ps1`, when deleting `$DataDir` (`%ProgramData%\dnsctl`), catch deletion errors (or check `Test-Path $DataDir` afterward) and emit a clear warning if `$DataDir` could not be removed (e.g., insufficient permissions or cancelled UAC), while keeping exit 0 only if cleanup succeeded or warning clearly on stderr.
- **Rationale**: Prevents silent leftover state in `%ProgramData%\dnsctl`.

## 3. MIT License & Documentation Sync
- **Decision**: Update `README.md` and `README.fa.md` to reference `LICENSE` (MIT License) with a badge/link, and update `docs/linux*.md` and `docs/windows*.md` to match the updated uninstaller behavior.
