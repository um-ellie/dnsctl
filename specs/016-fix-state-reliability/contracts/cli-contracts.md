# CLI Contracts: State Reporting, Elevation, Lookup, and Interruption

**Feature**: `016-fix-state-reliability`
**Date**: 2026-12-29

## 1. `dns status [--fast]`

- Inspects **all** supported managers for active overrides.
- If 1 or more overrides are active:
  - `Custom DNS : on`
  - `Manager    : <comma-separated active manager names>` (e.g., `NetworkManager` or `openresolv, NetworkManager`)
  - `Servers    : <active servers from /etc/resolv.conf or active override(s)>`
- If no overrides are active:
  - `Custom DNS : off`
  - `Manager    : <detected manager or unknown>`
- Lookup line:
  - `--fast` → `skipped`
  - Direct (`dig` present) → `ok` or `failed` (timeout: 3s per query)
  - Indirect (no `dig`) → `ok (indirect)` or `failed (indirect)` (timeout: 3s)

## 2. `dns off`

- Inspects **all** supported managers for active overrides.
- If none active → `[SKIP] Custom DNS is already off (manager: <detected>).`, exit `0`.
- For each active manager:
  - Removes/reverts its override and logs `[OK] Removed <manager> override: <path>`.
  - If removal fails, logs `[FAIL] Failed to restore DNS via <manager>.` and records `backend_recovery_hint <manager>`.
- If all succeeded → logs `[OK] Custom DNS disabled; original DNS restored (...)`, exit `0`.
- If any failed → prints `[INFO] Manual recovery commands:` with the exact command(s) for each failed manager, exits `7` (`EXIT_BACKEND`).

## 3. Privilege Elevation (`maybe_elevate`)

- When `id -u != 0`, invokes `sudo` passing only set variables from:
  `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, `DNS_ROOT`
  via `exec sudo -- env "${env_args[@]}" "$0" "$@"` (or without `env` if none are set).
- Unrelated variables are never forwarded.

## 4. Lookup Verification (`check_lookup`)

- Default timeout: `3` seconds (`LOOKUP_TIMEOUT=3`).
- If `dig` is in `PATH` and target server(s) are known:
  - Queries each server directly with `timeout 3 dig +time=3 +tries=1 "@<server>" "<domain>"`.
  - Succeeds if **at least one** configured server answers.
  - Fails (triggering rollback on `on`/`set`) if all configured servers fail.
- If `dig` is not in `PATH`:
  - Falls back to system lookup (`timeout 3 resolvectl query` or `timeout 3 getent hosts`).
  - Explicitly notes `indirect` in output (e.g., `Lookup (<domain>): ok (indirect)`).

## 5. Signal Interruption (`on_signal`) & Write-Failure Rollback

- Always exits with `9` (`EXIT_SIGNAL`) on `INT`/`TERM`/`HUP`.
- Messages:
  - Nothing changed (`ROLLBACK_ARMED=0`): `[FAIL] Interrupted by signal; nothing changed.`
  - Rollback succeeded (`ROLLBACK_ARMED=1`, `rollback` rc 0): `[FAIL] Interrupted by signal; previous DNS restored.`
  - Rollback failed (`ROLLBACK_ARMED=1`, `rollback` rc != 0): `[FAIL] Interrupted by signal; failed to restore previous DNS.` + manual recovery command printed to stderr.
- On active config write failure in `run_apply_transaction`:
  - Reports `previous DNS restored` only if `rollback` succeeded; otherwise reports `failed to restore previous DNS` + manual recovery command.
