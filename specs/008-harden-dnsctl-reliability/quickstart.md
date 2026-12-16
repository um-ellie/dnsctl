# Quickstart Validation Guide

## Prerequisites
- Linux environment with `bash` for running `linux/tests/test_dnsctl.sh`.
- Windows environment (PowerShell) for validating `windows/bin/dnsctl.ps1` and `windows/install.ps1`.

## Validation Steps

1. **Linux Test Suite**:
   Run the automated Linux test suite:
   ```bash
   bash linux/tests/test_dnsctl.sh
   ```
   Verify all existing tests pass along with new tests for:
   - `systemd-resolved` rollback when `RESOLVED_STATE` write fails.
   - `dns-set` saving without activating when `off`.
   - `dns-status` displaying `Saved      : <servers|none>`.
   - `uninstall.sh` removing `/etc/NetworkManager/conf.d/99-dnsctl.conf` even if `dns-off` fails.

2. **Windows Validation** (on Windows / PowerShell):
   - Verify `Cmd-Set` rolls back adapter DNS and `state.json` if `config.json` write fails while active.
   - Verify `Invoke-ApplyAndVerify` restores the previous adapter when the default-route adapter changes.
   - Verify `Cmd-Status` calls `Test-DnsLookup -Attempts 1` and outputs `Saved      : <servers|none>`.
   - Verify `install.ps1` generates `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, `dns-status.cmd` cleanly.
