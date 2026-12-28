# CLI Contracts: Ephemeral NetworkManager & Reliable `systemd-resolved`

**Feature**: `017-ephemeral-nm-resolved`
**Date**: 2026-12-29

## 1. NetworkManager Mode

- **Write target**: `${ROOT}/run/NetworkManager/conf.d/99-dns.conf`
- **Marker header** (first line): `# Managed by dns; do not edit manually.`
- **Migration check** (on `on`, `off`, `uninstall`):
  - If `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf` is a regular non-symlink file whose first line equals the marker header → remove it safely, log `[OK]`, and trigger `nmcli general reload conf` if NetworkManager is running.
  - Otherwise (missing marker or symlink) → never touch or delete it; log `[WARN] Unmanaged file left untouched: ...`.
- **`dns status` note**: When NetworkManager override is active, prints a note that the override under `/run/NetworkManager/conf.d` does not survive a reboot.

## 2. `systemd-resolved` Mode

- **Enable (`apply`)**:
  - Preserves existing `PREV_*` snapshot when updating an already-active link; otherwise captures `PREV_DNS`, `PREV_DOMAINS`, `PREV_DEFAULT_ROUTE` (`PREV_CAPTURED=1` if captured, `0` if unavailable).
  - Applies on target link `<iface>`:
    - `resolvectl dns <iface> <servers...>`
    - `resolvectl domain <iface> "~."`
    - `resolvectl default-route <iface> yes`
  - Persists ephemeral `${ROOT}/run/dns.resolved.state`.
- **Disable (`off`) & Rollback**:
  - Calls `resolvectl revert <iface>`.
  - If `PREV_CAPTURED=1`, restores `PREV_DNS`, `PREV_DOMAINS`, and `PREV_DEFAULT_ROUTE`.
  - If `PREV_CAPTURED != 1` or any restore step fails, reports that exact prior state could not be guaranteed/restored, prints `sudo resolvectl revert <iface> && sudo rm -f /run/dns.resolved.state`, and exits non-zero (for `off`).
- **`dns status`**:
  - Filters out local stub addresses (`127.0.0.53`, `127.0.0.54`) from `/etc/resolv.conf`.
  - Shows real upstream servers from active state or `resolvectl dns` output instead of stub addresses.
