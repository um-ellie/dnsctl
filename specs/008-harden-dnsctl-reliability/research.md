# Research: Harden dnsctl Reliability and Status UX

## Decisions & Rationale

### 1. Windows `Cmd-Set` Rollback & Active-Adapter Switching
- **Decision**: Have `Invoke-ApplyAndVerify` return a rollback closure (or state snapshot) and execute it if `Write-JsonAtomic -Path $ConfigFile` fails in `Cmd-Set`. When `$hadState` is true in `Invoke-ApplyAndVerify`, compare `$prevState.interface_index` against `$adapter.ifIndex`; if they differ, restore `$prevState.interface_index` using `$prevState.prior_ipv4`/`$prevState.prior_ipv6` before snapshotting and applying to the new `$adapter.ifIndex`.
- **Rationale**: Mirrors Linux `cmd_set` rollback on `write_atomic "$CONF_FILE"` failure and prevents orphaned DNS overrides when switching between Wi-Fi and Ethernet while `dnsctl` is active.
- **Alternatives considered**: Moving `Write-JsonAtomic` before `Invoke-ApplyAndVerify` — rejected because if `Invoke-ApplyAndVerify` fails, `config.json` would still be mutated on disk.

### 2. Linux `systemd-resolved` Partial-Apply Rollback & Backend Simplification
- **Decision**:
  - In `backend_apply` for `systemd-resolved`, if `write_atomic "$RESOLVED_STATE"` fails after `resolvectl dns` succeeds, either pass the target `$iface` to `backend_remove` / revert `$iface` directly when `$RESOLVED_STATE` does not yet exist, or track the pending interface so `rollback` always calls `resolvectl revert "$iface"`.
  - Remove `_CACHED_RC_SET` and `_CACHED_RC_OUT` global variables; query `resolvconf -l "$RESOLVCONF_IFACE"` directly when needed.
  - Extract a small `read_kv <file> <key>` helper for the 3 duplicated `while IFS= read -r` loops in `backend_active_servers`, `backend_apply`, and `backend_remove`.
- **Rationale**: Eliminates a real partial-failure leak in `systemd-resolved`, removes cross-function global state, and removes 3x duplicated parsing code without changing external behavior.
- **Alternatives considered**: Writing `$RESOLVED_STATE` before `resolvectl dns` — rejected because if `resolvectl dns` fails, `state` would falsely indicate `on` if cleanup failed.

### 3. Single-Attempt `dns-status` Lookup & IP Validation Cleanup
- **Decision**:
  - Add `[int]$Attempts = 3` parameter to `Test-DnsLookup` in `windows/bin/dnsctl.ps1`, and call `Test-DnsLookup -Attempts 1` in `Cmd-Status`.
  - Simplify `Test-ValidIPv4` / `Test-ValidIPv6` in `windows/bin/dnsctl.ps1` using `[System.Net.IPAddress]::TryParse` combined with `AddressFamily` check (`InterNetwork` / `InterNetworkV6`) and an explicit leading-zero octet guard for IPv4 (`^\d+(\.\d+){3}$` with no `0[0-9]` octets, since `IPAddress.TryParse` accepts shorthand like `1.1` or octal/leading zeros in some forms).
  - Tidy `is_valid_ipv6` in `linux/bin/dnsctl` while preserving all existing test cases (compressed `::`, IPv4-mapped `::ffff:1.2.3.4`, rejecting `:::`, leading/trailing single `:`, >8 groups, bare `::`).
- **Rationale**: Eliminates ~700ms+ artificial delay in `dns-status` on Windows when offline/broken, and reduces validation complexity while keeping strict IPv4/IPv6 semantics.
- **Alternatives considered**: Removing `Test-DnsLookup` from `Cmd-Status` — rejected because `Lookup : ok|failed` is part of the `dns-status` output contract.

### 4. Preserving `dns-set` / `dns-on` Separation & `dns-status` Saved DNS Visibility
- **Decision**:
  - Keep `dns-set` strictly for saving DNS servers (and updating active DNS only if already `on`, per existing behavior) — do **not** add `--apply` or auto-activation when `off`. Keep `dns-on` strictly for activating saved DNS.
  - Add a `Saved      : <servers|none>` line to `dns-status` output on both Linux and Windows so users can see what `dns-on` will activate even when `Custom DNS : off`.
- **Rationale**: Directly honors user direction (`dns-set` only saves; `dns-on` always activates) while solving the visibility gap when `Custom DNS : off`.
- **Alternatives considered**: Modifying `dns-set` to activate when `off` or adding `dns-on <server>` — rejected per user's explicit constraint.

### 5. Installer/Uninstaller & Elevation Hardening
- **Decision**:
  - In `windows/install.ps1`, generate `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, `dns-status.cmd` with an explicit wrapper template string (`@echo off\r\npowershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0dnsctl.ps1" <sub> %*\r\n`) instead of regex-replacing `dnsctl.cmd`.
  - In `linux/uninstall.sh`, call `remove_privileged_file "$NM_DROPIN"` where `NM_DROPIN="${ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf"`.
  - In `Invoke-Elevated` (`windows/bin/dnsctl.ps1`), escape single quotes in `$outFile`, `$errFile`, `$codeFile` before interpolating into `$inner`, and use `[int]::TryParse` when reading `$codeFile` (falling back to `$proc.ExitCode` or `$EXIT_ABORT`).
- **Rationale**: Removes fragile regex coupling, prevents leftover NetworkManager config on uninstall, and avoids PowerShell syntax/cast crashes on special paths or aborted elevated processes.
- **Alternatives considered**: None needed; all changes are local and minimal.
