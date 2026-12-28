# Data Model: Ephemeral NetworkManager Overrides & Reliable `systemd-resolved` Mode

**Feature**: `017-ephemeral-nm-resolved`
**Date**: 2026-12-29

## Ephemeral Runtime Files

| Entity | Path | Persistent Across Reboot? | Rules |
|--------|------|---------------------------|-------|
| Ephemeral NM drop-in | `${ROOT}/run/NetworkManager/conf.d/99-dns.conf` | No (cleared on reboot) | Starts with `# Managed by dns; do not edit manually.` |
| Old `/etc` NM drop-in (migration only) | `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf` | Yes (legacy location) | Removed on `on`/`off`/`uninstall` **only** if regular non-symlink file starting with the managed marker; otherwise left untouched with `[WARN]` |
| `systemd-resolved` state file | `${ROOT}/run/dns.resolved.state` | No (cleared on reboot) | Keys: `INTERFACE`, `SERVERS`, `PREV_CAPTURED`, `PREV_DNS`, `PREV_DOMAINS`, `PREV_DEFAULT_ROUTE` |

## Files Modified

| File | Action | Purpose |
|------|--------|---------|
| `linux/bin/dns` | Modify | Move NM drop-in to `/run`, add safe `/etc` migration helper, add `systemd-resolved` `~.` + `default-route yes` + link snapshot/restore, filter `127.0.0.53`/`127.0.0.54` in `status`, note ephemeral NM persistence in `status` |
| `linux/tests/test_dns.sh` | Modify | Add mock tests for `/run` NM drop-in, safe `/etc` migration & unmanaged preservation, `systemd-resolved` `~.` routing, stub filtering, and exact prior link restore / unguaranteed restore warning |
| `README.md` | Modify | Document Home+`sudo` security trade-off, ephemeral `/run` NM override, and `systemd-resolved` reliability |
| `README.fa.md` | Modify | Persian mirror of `README.md` |
| `docs/linux.md` | Modify | Update NM path/reboot persistence, `systemd-resolved` behavior, security trade-off, and add real-system manual test checklist (NM + `systemd-resolved` + reboot) |
| `docs/linux.fa.md` | Modify | Persian mirror of `docs/linux.md` |
