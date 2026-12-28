# Data Model: Fix State Reporting, Elevation, Lookup, and Interruption Reliability

**Feature**: `016-fix-state-reliability`
**Date**: 2026-12-29

This feature fixes runtime behavior in `linux/bin/dns` without adding new persistent files.

## Key Runtime Entities

| Entity | Representation | Rules / Invariants |
|--------|----------------|--------------------|
| Active Manager Override | Output entries of `list_active_backends()`: any subset of `openresolv`, `NetworkManager`, `systemd-resolved` | Checked independently of `detect_backend()` priority |
| Manual Recovery Hint | `backend_recovery_hint <mgr> [iface]` | `openresolv`: `sudo resolvconf -d dns`; `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dns.conf && sudo nmcli general reload conf`; `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dns.resolved.state` |
| Elevation Allowlist | `ELEVATE_ENV_VARS=(DNS_TEST_DOMAIN DNS_CONFIG_DIR XDG_CONFIG_HOME DNS_ROOT)` | Forwarded via `sudo -- env VAR=VAL ...` only when set in caller env; unrelated vars never forwarded |
| Lookup Verification Mode | `LAST_LOOKUP_METHOD` (`direct` or `indirect`) and `LOOKUP_TIMEOUT=3` | `direct` when `dig` is available and server(s) are queried directly; `indirect` when falling back to system lookup |
| Interruption Outcome | Branch of `on_signal()` on `ROLLBACK_ARMED` and `rollback` exit status | Exactly one of: nothing changed, previous DNS restored, or failed to restore (+ manual recovery hint) |

## Files Modified

| File | Action | Purpose |
|------|--------|---------|
| `linux/bin/dns` | Modify | Implement cross-manager discovery/cleanup, allowlisted `sudo` env forwarding, optional direct `dig` check with 3s timeout, and honest signal/rollback messages |
| `linux/tests/test_dns.sh` | Modify | Add regression tests for all 4 problems (failing before the fix, passing after) without touching host DNS |
| `docs/linux.md` | Modify | Briefly note cross-manager `off`/`status`, allowlisted `sudo` env vars, optional `dig` + 3s timeout, and honest signal reporting |
| `docs/linux.fa.md` | Modify | Persian mirror of `docs/linux.md` updates |
