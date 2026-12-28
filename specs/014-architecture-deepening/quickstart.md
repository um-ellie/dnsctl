# Quickstart Validation Guide

**Feature**: `014-architecture-deepening`  
**Date**: 2026-12-28

## Prerequisites

- Linux environment with `bash` (4+), `flock`, `timeout`, `getent`, `stat`, `mktemp`.
- No root privileges required (all tests run in isolated temp directories via `DNS_ROOT`).

## Validation Commands

1. **Verify generated shared blocks have zero drift**:
   ```bash
   bash linux/scripts/sync-shared.sh --check
   ```
   Expected: exit `0`.

2. **Run syntax checks across all executable scripts**:
   ```bash
   bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/lib/shared.sh linux/scripts/sync-shared.sh linux/tests/test_dns.sh
   ```
   Expected: exit `0`, no output.

3. **Run the full isolated mock-root test suite**:
   ```bash
   bash linux/tests/test_dns.sh
   ```
   Expected: exit `0`, `0 failed`, including all 140 baseline assertions plus new checks for:
   - `sync-shared.sh --check`
   - CLI vs standalone uninstall parity (dry-run, clean removal, unrelated-file preservation, partial failure)
   - Signal rollback (`SIGTERM` → exit `9`, prior DNS restored)
   - `systemd-resolved` interface switching (`eth0` → `wlan0`)
   - Malformed/partial configuration handling
   - Parameterized single-backend mock environments

4. **Re-sync check (after any edit to `linux/lib/shared.sh`)**:
   ```bash
   bash linux/scripts/sync-shared.sh && bash linux/tests/test_dns.sh
   ```
   Expected: generated blocks updated cleanly and all tests pass.
