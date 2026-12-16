# Quickstart Validation Guide: Harden and Optimize dnsctl

**Feature**: `005-harden-optimize-dnsctl` | **Date**: 2026-12-16

## Prerequisites
- Linux: `bash` (with `flock`, `timeout`, `getent`), existing test suite at `linux/tests/test_dnsctl.sh`.
- Windows 11: PowerShell 5.1+, Pester / `windows/tests/test_dnsctl.ps1`.

## Validation Scenarios

1. **Run Full Linux Test Suite**:
   ```bash
   bash linux/tests/test_dnsctl.sh
   ```
   Expected: All existing 76+ tests pass plus new tests covering:
   - `systemd-resolved` (`resolvectl`) detection, apply, status, rollback, and off
   - `cmd_set` rollback when `CONF_FILE` write fails
   - `--no-verify` and `DNSCTL_TEST_DOMAIN` behavior
   - `dnsctl presets` output
   - IPv4-mapped IPv6 validation (`::ffff:1.1.1.1`)
   - Progressive backoff timing on lookup failure (< 4s)

2. **Run Full Windows Test Suite**:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File windows/tests/test_dnsctl.ps1
   ```
   Expected: All existing tests pass plus new tests covering:
   - Mixed static IPv4 + DHCP IPv6 restoration without clobbering IPv4
   - IPv4-only apply clearing/isolating prior IPv6 static DNS
   - `--no-verify` and `DNSCTL_TEST_DOMAIN`
   - `dnsctl presets` output
   - Installer generating wrapper shortcuts from single template

3. **Verify Preset Discovery**:
   ```bash
   ./linux/bin/dnsctl presets
   ```
   Expected: Prints `cloudflare`, `google`, and `quad9` with their server IPs.
