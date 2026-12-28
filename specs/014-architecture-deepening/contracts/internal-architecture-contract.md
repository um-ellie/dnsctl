# Internal Architecture Contract: Deepened Modules

**Feature**: `014-architecture-deepening`  
**Date**: 2026-12-28

External CLI and installer contracts remain **100% compatible** with:
- [cli-contract.md](../../013-dns-cli-redesign/contracts/cli-contract.md)
- [installer-contract.md](../../013-dns-cli-redesign/contracts/installer-contract.md)

## 1. Shared Source & Sync Contract (`linux/lib/shared.sh`, `linux/scripts/sync-shared.sh`)

- `linux/lib/shared.sh` is the single authoritative source for:
  - Artifact inventory arrays/constants (`LEGACY_CLI_NAMES`, `CURRENT_CLI_NAME`, `NM_DROPIN_NAME`, `LEGACY_NM_DROPIN_NAME`, etc.)
  - `resolve_invoker_home`
  - `is_openresolv_available`
  - `openresolv_iface_active`
  - `run_uninstall` (full reversion, removal, dry-run, empty-dir removal, verification pass, and manual recovery reporting)
- `linux/scripts/sync-shared.sh`:
  - Without flags: deterministically updates `# BEGIN GENERATED: ...` / `# END GENERATED: ...` blocks in `linux/bin/dns`, `linux/uninstall.sh`, and `linux/install.sh`.
  - With `--check`: exits `0` iff all generated blocks match `linux/lib/shared.sh` byte-for-byte; otherwise prints diff summary and exits `1`.
- No runtime dependency on `linux/lib/shared.sh` is introduced for end users.

## 2. Backend Seam Contract (`linux/bin/dns`)

- Callers interact with DNS managers only through:
  - `detect_backend` (uses canonical `is_openresolv_available`)
  - `backend_op <status|legacy_status|servers|override_path|apply|remove|remove_legacy|verify_lookup> [args...]`
  - `check_lookup <attempts>` (retries `backend_op verify_lookup "$TEST_DOMAIN"` with progressive backoff `0.2s`, `0.5s`; returns `0` immediately when `NO_VERIFY=1`).
- The 7 single-line `backend_*` wrapper functions are removed.
- `cmd_status` uses `check_lookup 1` (unless `--fast`) so lookup semantics match `apply_transaction`.

## 3. Mutation Transaction Contract (`linux/bin/dns`)

- `enter_mutation_context <orig_args...>` encapsulates `maybe_elevate`, `acquire_lock`, and `init_user_paths`.
- `run_apply_transaction <post_apply_fn> <ip...>` encapsulates:
  - Snapshotting `PREV_ACTIVE` and `PREV_SERVERS`
  - Setting `ROLLBACK_ARMED=1`
  - Calling `backend_op apply`
  - Calling `check_lookup 3`
  - Running optional post-apply hook (e.g., `write_user_config`) while rollback remains armed
  - Disarming `ROLLBACK_ARMED=0` on success, or rolling back and dying with the exact exit code on failure.
- `cmd_on`, `cmd_off`, and active `cmd_set` all enter through this contract; `main()` performs only argument routing.
