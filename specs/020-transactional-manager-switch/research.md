# Research: Transactional DNS Manager Switching (`v1.0.1`)

**Feature**: `020-transactional-manager-switch`
**Date**: 2026-12-29

## Decisions

### 1. Snapshot-Before-Remove Inside `run_apply_transaction()`
- **Decision**: Move stale other-manager removal out of `cmd_on`/`cmd_set` and into `run_apply_transaction()` **after** snapshotting all active managers (`PREV_MGRS`, `PREV_MGR_SERVERS`, and `PREV_RES_STATE_BODY` for `systemd-resolved`) and arming `ROLLBACK_ARMED=1`.
- **Rationale**: Ensures every single failure path—apply failure, lookup failure, config write failure, and signal interruption—executes the exact same unified `rollback()`.

### 2. Full Cross-Manager Rollback
- **Decision**: `rollback()` first clears/restores the target `$BACKEND`, then restores every other manager recorded in `SWITCH_TARGET_REMOVED` back to its snapshotted servers (and preserves `PREV_RES_STATE_BODY` for `systemd-resolved` so its prior link snapshot stays intact). If any step fails, `rollback()` records the manager's recovery hint in `ROLLBACK_FAILED_HINTS` and returns `1`.
- **Rationale**: Guarantees the previous override is never silently lost during a failed manager switch, and never falsely claims rollback succeeded.

### 3. Patch Release `v1.0.1`
- **Decision**: Bump `DNS_VERSION` (`linux/bin/dns`), `DEFAULT_REF` (`install`, `uninstall`), docs, and version/URL test assertions to `v1.0.1`. Leave the existing `v1.0.0` tag untouched.
- **Rationale**: Satisfies immutable release tag constraint.
