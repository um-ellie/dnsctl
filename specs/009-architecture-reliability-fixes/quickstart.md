# Quickstart Validation Guide

**Feature**: `009-architecture-reliability-fixes`

## Prerequisites
* Linux: Bash 4+, `flock`, `timeout`, `getent`, `awk`.
* Windows 11: PowerShell 5.1+ (for Windows mock test suite).

## Validation Commands

1. **Run Linux isolated mock-root test suite**:
   ```bash
   bash linux/tests/test_dnsctl.sh
   ```
   Expected: All existing 94+ tests and new tests for signal-safe `dns-set` rollback, system-resolver verification, `dns-status --fast` / 1s timeout, and `systemd-resolved` interface switching pass with 0 failures.

2. **Verify `dns-set` vs `dns-on` separation**:
   * With `dnsctl` off, run `dns-set 9.9.9.9` → saves config, `dns-status --fast` reports `Custom DNS : off` and `Saved      : 9.9.9.9`.
   * Run `dns-on 9.9.9.9` → exits `1` (usage error).
   * Run `dns-on` → activates `9.9.9.9`.

3. **Verify Windows isolated mock test suite** (on Windows):
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File windows\tests\test_dnsctl.ps1
   ```
   Expected: All existing tests plus adapter-switch rollback state-clearing and `dns-status --fast` tests pass.
