# Research: Pre-Release Correctness Fixes

**Feature**: `019-pre-release-correctness`
**Date**: 2026-12-29

## Decisions

### 1. Strict `dig` Reply Validation
- **Decision**: Query with `dig +time="$LOOKUP_TIMEOUT" +tries=1 +nocmd +noall +comments +answer "@${srv}" "$TEST_DOMAIN"`. Accept the reply only when:
  1. `dig` exits `0`,
  2. output matches `status: NOERROR`,
  3. output does not report `ANSWER: 0`, and
  4. output contains at least one non-empty, non-comment (`;`-) answer record line.
- **Rationale**: `dig` exits `0` on `SERVFAIL`, `REFUSED`, `NXDOMAIN`, and empty answers. Parsing `+comments +answer` in pure Bash catches every failure mode with zero extra tools.

### 2. Shared Active-Override Discovery (`list_active_backends`)
- **Decision**: Use `list_active_backends()` across all 5 commands (`set`, `on`, `off`, `status`, `uninstall`). Add `clear_other_active_backends <target_backend>` called by `cmd_on` and active `cmd_set` so any stale override on another manager is removed cleanly before/when applying, guaranteeing at most one active override afterward.
- **Rationale**: Eliminates drift between `set`/`on` and `off`/`status`/`uninstall`.

### 3. Live `systemd-resolved` Server Read in `cmd_status`
- **Decision**: When `systemd-resolved` is active and `/etc/resolv.conf` only lists local stub addresses (`127.0.0.53`/`127.0.0.54`), read the affected link's live DNS via `resolvectl dns "$iface"`. Never fall back to saved `expected` values as if they were live; if unreadable, display `unreadable` and emit a `[WARN]`.
- **Rationale**: Makes drift detection actually work on stub-resolver systems and prevents hiding unreadable state behind stale saved numbers.

### 4. Shared `resolved_restore_link_state` for `off` and `uninstall`
- **Decision**: Have `resolved_restore_link_state()` use `shared_run_priv resolvectl ...` and call the exact same helper in both `_backend_resolved remove` (`cmd_off`) and `run_uninstall()`.
- **Rationale**: Eliminates divergence between `off` and `uninstall` so both preserve prior link settings and fail honestly with manual recovery hints when restoration cannot be guaranteed.
