# Quickstart Validation Guide: Fix Audit Findings

**Feature**: `007-fix-audit-findings` | **Date**: 2026-12-16

## Validation Checks

1. Run Linux test suite:
   ```bash
   bash linux/tests/test_dnsctl.sh
   ```
   Expected: All tests pass, including verification that `uninstall.sh` removes `dnsctl.conf`, `dnsctl.lock`, and `dnsctl.resolved.state`.
2. Verify `README.md` and `README.fa.md` link to `LICENSE` (MIT License) and `docs/linux*.md` / `docs/windows*.md` reflect the updated uninstaller behavior.
