# Research: Architecture & Reliability Fixes

**Feature**: `009-architecture-reliability-fixes`  
**Date**: 2026-12-16

## 1. Command Separation & Signal-Safe Rollback (`dns-set` vs `dns-on`)

* **Decision**: Keep `dns-set` strictly for validating and saving custom DNS servers (plus updating active DNS if already `on`), and keep `dns-on` strictly for enabling previously saved DNS (defaulting to `cloudflare` if unset) without accepting server/preset arguments. In `cmd_set` on Linux, keep `ROLLBACK_ARMED=1` across `write_atomic "$CONF_FILE"` and disarm only after the config write succeeds.
* **Rationale**: Preserves the user's explicit separation of `dns-set` and `dns-on`, keeps all existing `dns-set when off` behavior intact, and closes the race window where a `SIGINT`/`SIGTERM` during config persistence leaves active DNS mutated without saving the config.
* **Alternatives considered**: Combining `dns-set` and `dns-on` into one command (rejected per user constraint).

## 2. System-Resolver Lookup Verification & Fast Status Timeout

* **Decision**:
  1. In Linux `verify_lookup`, remove the `dig @"$server"` branch so verification always probes through the active system resolver (`resolvectl query` for `systemd-resolved` when `ROOT` is empty, `getent hosts` otherwise).
  2. In `cmd_status` (Linux) and `Cmd-Status` (Windows), cap the lookup probe at 1 second (`timeout 1 getent hosts` on Linux; 1-second bounded lookup on Windows) and add `--fast` to skip the lookup probe entirely (`Lookup     : skipped`).
* **Rationale**: Querying `@$server` with `dig` bypasses `/etc/resolv.conf` and masks broken `openresolv`/`NetworkManager` wiring. A 1-second cap (down from 3s+ on Linux and unbounded `Resolve-DnsName` on Windows) prevents `dns-status` from stalling when offline.
* **Alternatives considered**: Keeping `dig @$server` as a fallback (rejected because it tests upstream reachability rather than local system DNS resolution).

## 3. Linux Backend Module Consolidation & Route-Switch Handling

* **Decision**:
  1. Consolidate `openresolv`, `NetworkManager`, and `systemd-resolved` operations (`status`, `active_servers`, `apply`, `remove`) into cohesive per-backend sections behind the `backend_*` interface.
  2. In `systemd-resolved` `backend_apply`, compare the interface stored in `$RESOLVED_STATE` against `resolved_default_iface`; if the active interface changed, revert the old interface before applying to the new interface (matching Windows).
  3. In `linux/uninstall.sh`, invoke `dns-off` first and share or source state/config path definitions cleanly (keeping fallback removal only if `dnsctl` is absent).
* **Rationale**: Improves locality for backend changes, fixes stale-interface application when switching between Ethernet and Wi-Fi, and prevents path drift between `dnsctl` and `uninstall.sh`.
* **Alternatives considered**: Splitting Linux into multiple sourced files (rejected to keep `linux/bin/dnsctl` a single self-contained executable).

## 4. Windows Adapter-Switch State Sync & Unified DNS Writer

* **Decision**:
  1. In `Invoke-ApplyAndVerify`, if `$adapterChanged` is true and applying/verifying on the new adapter fails after reverting the old adapter, remove `$StateFile` in `$rollback` so `dns-status` accurately reports `off`.
  2. Unify `Apply-AdapterDns` and `Restore-AdapterDns` into a single `Set-AdapterDnsState` helper that handles DHCP reset and static server application uniformly.
* **Rationale**: Eliminates stale `active: true` state after a failed adapter switch and removes duplicated `Set-DnsClientServerAddress` branching.
* **Alternatives considered**: Deferring old-adapter revert until after new-adapter verification (riskier if two adapters hold conflicting static DNS during lookup).

## 5. Single Source of Truth for Presets & CLI Option Parsing

* **Decision**: Define an ordered preset list (`PRESET_ORDER` on Linux, `$PresetOrder` on Windows) driving `cmd_presets` and help text, and centralize `--no-verify` / `--fast` / unknown-flag validation cleanly.
* **Rationale**: Adding or updating a preset touches one place instead of three, and flag errors remain consistent across subcommands.
* **Alternatives considered**: Dynamic help generation from reflection (overkill for a small shell/PowerShell CLI).
