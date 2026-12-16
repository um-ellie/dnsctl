# Research: Bilingual Documentation Refresh

**Feature**: `010-bilingual-docs-refresh`  
**Date**: 2026-12-16

## Code-vs-Docs Mismatches Found

Comparing current source code (`linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `windows/bin/dnsctl.ps1`, `windows/install.ps1`, `windows/uninstall.ps1`, `windows/wrappers/dnsctl.cmd`, `install`) against existing documentation (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, `docs/windows.fa.md`):

1. **`dns-status` output lines & timeout (Linux & Windows)**:
   - Existing `docs/linux.md` and `docs/windows.md` state `dns-status` prints 4 lines and Linux uses `timeout 3`.
   - Current code prints **5 lines** (`Custom DNS`, `Servers`, `Saved`, `Manager`, `Lookup`), caps the lookup probe at **1 second** (`timeout 1` on Linux; `1000ms` `GetHostAddressesAsync` on Windows), and supports `--fast` (`Lookup     : skipped`).
2. **Linux `verify_lookup` method**:
   - Existing `docs/linux.md` states `verify_lookup` uses `dig +time=1 +tries=1 @"$server"`.
   - Current code removed `dig @$server` and always verifies through the active system resolver (`resolvectl query` for `systemd-resolved` when `DNSCTL_ROOT` is empty, otherwise `getent hosts`).
3. **Linux `uninstall.sh` cleanup mechanism**:
   - Existing `docs/linux.md` states `uninstall.sh` runs `dns-status` and `dns-off`.
   - Current `linux/uninstall.sh` invokes `dnsctl _purge` when `dnsctl` is present, and falls back to removing `/etc/dnsctl.conf`, `/run/dnsctl.lock`, `/run/dnsctl.resolved.state`, and `/etc/NetworkManager/conf.d/99-dnsctl.conf` only when `dnsctl` is absent.
4. **Linux `systemd-resolved` route switching & `cmd_set` signal safety**:
   - Current `linux/bin/dnsctl` reverts the previous `systemd-resolved` interface if `resolved_default_iface` changed, and keeps `ROLLBACK_ARMED=1` through `write_atomic "$CONF_FILE"` in `cmd_set`.
5. **Windows `Set-AdapterDnsState` & failed adapter-switch state**:
   - Existing `docs/windows.md` references `Restore-AdapterDns` (now unified into `Set-AdapterDnsState`) and omits that a failed adapter switch clears `state.json` after reverting the prior adapter so `dns-status` reports `off`.
6. **Persian RTL formatting**:
   - Wrap Persian markdown files (`README.fa.md`, `docs/linux.fa.md`, `docs/windows.fa.md`) or prose cleanly for GitHub RTL rendering while keeping all code blocks, commands, paths, and inline code in English/LTR.

## Decisions

* **Decision**: Keep the 6-file documentation structure (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, `docs/windows.fa.md`) and rewrite each pair to be 100% symmetric and verified against the current source code.
* **Rationale**: Matches the user's exact layout and accuracy requirements without inventing files or altering source code.
