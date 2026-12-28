# Data Model: Transactional DNS Manager Switching (`v1.0.1`)

**Feature**: `020-transactional-manager-switch`
**Date**: 2026-12-29

No new persistent files. Runtime transaction state in `linux/bin/dns`:

| Variable | Type | Role |
|----------|------|------|
| `PREV_MGRS` | Array | Active manager names snapshotted before removing stale overrides |
| `PREV_MGR_SERVERS` | Array | Parallel array of server lists for each entry in `PREV_MGRS` |
| `PREV_RES_STATE_BODY` | String | Raw copy of `/run/dns.resolved.state` if `systemd-resolved` was active |
| `SWITCH_TARGET_REMOVED` | Array | Old manager names removed during the current transaction |
| `ROLLBACK_FAILED_HINTS` | Array | Manual recovery commands for any manager whose rollback failed |

## Files Modified

- `linux/bin/dns` (transactional switch + `DNS_VERSION="v1.0.1"`)
- `install`, `uninstall` (`DEFAULT_REF="v1.0.1"`)
- `linux/tests/test_dns.sh` (cross-manager switch rollback tests + `v1.0.1` assertions)
- `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md` (`v1.0.1` release references)
