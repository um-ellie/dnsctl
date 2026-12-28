# Research: Fix State Reporting, Elevation, Lookup, and Interruption Reliability

**Feature**: `016-fix-state-reliability`
**Date**: 2026-12-29

## Decisions

### 1. Cross-Manager Override Discovery (`list_active_backends`)

- **Decision**: Introduce a single helper `list_active_backends()` that independently checks all three supported DNS managers regardless of detection priority:
  - `openresolv`: `is_openresolv_available && openresolv_iface_active "$RESOLVCONF_IFACE"`
  - `NetworkManager`: `shared_path_present "$NM_DROPIN"`
  - `systemd-resolved`: `shared_path_present "$RESOLVED_STATE"`
- **Rationale**: Checking only `detect_backend()` hides overrides left behind by a lower-priority manager when a higher-priority manager is installed later. Checking all three keeps `dns status`, `dns off`, and `dns uninstall` aligned with real system state.
- **Alternatives considered**:
  - Persisting the active manager name in `~/.config/dns/config`: Rejected because it violates the stateless-in-config design and drifts if the user installs/removes managers or edits `/etc`.

### 2. Allowlisted Environment Forwarding on `sudo`

- **Decision**: In `maybe_elevate()`, construct an explicit allowlist of only the environment variables this tool needs (`DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, `DNS_ROOT`). For each variable that is actually set (`[ -n "${!var+x}" ]`), append `var=value` to an array and invoke:
  `exec sudo -- env "${env_args[@]}" "$0" "$@"` (or `exec sudo -- "$0" "$@"` if none are set).
- **Rationale**: Uses standard POSIX/coreutils `env` syntax (portable across `sudo` configurations that restrict `--preserve-env`), never injects unset variables as empty strings, and never forwards unrelated environment variables.
- **Alternatives considered**:
  - `sudo -E`: Rejected because it forwards the entire caller environment, violating requirement FR-005.
  - `sudo --preserve-env=...`: Rejected because some `sudo` versions/policies handle it inconsistently and `sudo -- env VAR=VAL` is simpler and uniformly testable with a mock `sudo`.

### 3. Direct Server Verification via Optional `dig` & 3-Second Default Timeout

- **Decision**:
  - Define `LOOKUP_TIMEOUT=3`.
  - When `dig` is in `PATH` and target server(s) are known, query each configured server directly:
    `timeout "$LOOKUP_TIMEOUT" dig +time="$LOOKUP_TIMEOUT" +tries=1 "@${srv}" "$TEST_DOMAIN" >/dev/null 2>&1`
    Succeed as soon as any configured server answers (exit `0`).
  - When `dig` is not in `PATH`, fall back to `timeout "$LOOKUP_TIMEOUT" getent hosts "$TEST_DOMAIN"` (or `resolvectl query` when `systemd-resolved` and `DNS_ROOT` is empty), and set `LAST_LOOKUP_METHOD="indirect"` so user-facing output explicitly labels the check as indirect.
- **Rationale**: `dig @<server>` bypasses `/etc/hosts` and system resolver caches, testing the actual configured server. Raising the default timeout from 1s to 3s avoids needless rollbacks on slower links while remaining fast. Keeping `dig` optional preserves zero mandatory new dependencies.
- **Alternatives considered**:
  - Raw UDP DNS packet crafting in pure Bash: Rejected as fragile and overly complex.
  - Requiring `dig`: Explicitly disallowed by constraints.

### 4. Honest Signal Interruption & Rollback Reporting

- **Decision**:
  - In `on_signal()`, branch on `ROLLBACK_ARMED` and the return code of `rollback`:
    - `ROLLBACK_ARMED=0`: `"Interrupted by signal; nothing changed."`
    - `ROLLBACK_ARMED=1` and `rollback` succeeds: `"Interrupted by signal; previous DNS restored."`
    - `ROLLBACK_ARMED=1` and `rollback` fails: `"Interrupted by signal; failed to restore previous DNS."` plus `backend_recovery_hint "$BACKEND"`.
  - Apply the same honest check in `run_apply_transaction()` when post-apply config write fails.
- **Rationale**: Users must never be told "previous DNS restored" when nothing changed or when rollback failed.
- **Alternatives considered**:
  - Suppressing the signal message when `ROLLBACK_ARMED=0`: Rejected because users still need clear confirmation that the interruption left DNS unchanged.
