# Data Model: Pre-Release Correctness Fixes

**Feature**: `019-pre-release-correctness`
**Date**: 2026-12-29

No new persistent files or schema changes. Key behavioral invariants:

| Helper / Seam | Role | Invariant |
|---------------|------|-----------|
| `dig_server_ok <server>` | Validates one server via `dig +comments +answer` | Returns `0` only on exit `0` + `status: NOERROR` + ≥1 answer record |
| `list_active_backends()` | Single source of truth for active overrides | Shared by `set`, `on`, `off`, `status`, `uninstall` |
| `clear_other_active_backends <mgr>` | Clears stale overrides on other managers | At most 1 override remains active after `on` or `set` |
| `resolved_restore_link_state()` | Shared restore helper for `systemd-resolved` | Used by both `cmd_off` and `run_uninstall` |
| Live link read in `cmd_status` | Reads `resolvectl dns "$iface"` on stub systems | Never substitutes saved `expected` values as live |

## Files Modified

- `linux/bin/dns`
- `linux/tests/test_dns.sh`
