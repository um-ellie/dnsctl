# Research: Architecture Deepening and Consistency Improvements

**Feature**: `014-architecture-deepening`  
**Date**: 2026-12-28

## 1. Single-Source Uninstall & Artifact Inventory With Standalone Distribution

- **Decision**: Maintain one canonical source file (`linux/lib/shared.sh`) containing the artifact inventory, `resolve_invoker_home`, `is_openresolv_available`, and the complete `uninstall` engine (reversion, removal, dry-run, directory preservation, verification, failure reporting). Use a small deterministic generator script (`linux/scripts/sync-shared.sh`) with `--check` mode to embed generated blocks between `# BEGIN GENERATED: shared` and `# END GENERATED: shared` markers in `linux/bin/dns`, `linux/uninstall.sh`, and the legacy artifact list in `linux/install.sh`. Wire `sync-shared.sh --check` into `linux/tests/test_dns.sh`.
- **Rationale**:
  - Satisfies **SC-001** (single authoritative place for artifact rules and uninstall behavior; zero manual copy-paste drift).
  - Satisfies **FR-003** and **FR-014** (`linux/bin/dns`, `linux/uninstall.sh`, and `linux/install.sh` remain completely self-contained with zero extra runtime dependencies or network fetches for `curl | bash`).
  - Any edit to a standalone script that drifts from `linux/lib/shared.sh` immediately fails `linux/tests/test_dns.sh`.
- **Alternatives considered**:
  - *Runtime `source` from `~/.local/lib/dns/shared.sh`*: Rejected because it breaks single-file `curl | bash` uninstall, breaks missing-binary recovery, and changes installation layout.
  - *Keep manual duplicates with parity tests only*: Rejected because it still forces editing 2–3 files for every artifact change and permits un-tested code drift.
  - *Have `dns uninstall` call `uninstall.sh`*: Rejected because `linux/bin/dns` is installed to `~/.local/bin/dns` without `uninstall.sh` beside it.

## 2. Backend Module Interface & Lookup Verification Parity

- **Decision**: Collapse the 7 single-line forwarding functions (`backend_status`, `backend_legacy_status`, `backend_active_servers`, `backend_override_path`, `backend_apply`, `backend_remove`, `backend_remove_legacy`) into a single `backend_op <op> [args...]` seam dispatching to the 3 adapters (`_backend_openresolv`, `_backend_nm`, `_backend_resolved`). Add `verify_lookup` as a backend adapter op and share a single `check_lookup <attempts>` helper between `apply_transaction` (3 attempts with progressive backoff) and `cmd_status` (1 attempt unless `--fast`).
- **Rationale**:
  - Three real adapters justify a real seam; 7 one-line forwarders only inflate interface width with zero depth.
  - Eliminates `$BACKEND = "systemd-resolved"` leakage outside the backend module.
  - Guarantees `dns status` and `dns on`/`set` use identical lookup semantics for the active manager.
  - Reuses canonical `is_openresolv_available` from `linux/lib/shared.sh` in `detect_backend`, uninstall cleanup, and post-uninstall verification (1 definition instead of 4).
- **Alternatives considered**:
  - *Separate file per backend*: Rejected as over-engineering for a self-contained single-file Bash executable.

## 3. Mutation Transaction Lifecycle

- **Decision**: Extract a single `with_mutation_lock` / `apply_transaction` helper in `linux/bin/dns` that owns:
  1. `maybe_elevate` (with original args)
  2. `acquire_lock`
  3. `init_user_paths` (using canonical `resolve_invoker_home`)
  4. Backend detection / prior-state snapshot
  5. Signal-safe rollback arming before apply, and automatic disarming only after apply, lookup verification, and optional `write_user_config` complete cleanly.
  Move `off` elevation/locking from `main()` into `cmd_off` so `main()` is strictly a command router. Unify the duplicated inactive `write_user_config` branch in `cmd_set` into a small `save_config_and_report` helper.
- **Rationale**:
  - Places all mutation ordering invariants in one place (**locality**).
  - Prevents callers from forgetting to disarm `ROLLBACK_ARMED` or running `init_user_paths` out of order.
  - Keeps `dns set` (when inactive) completely free of `sudo` and lock acquisition.
- **Alternatives considered**:
  - *Keep inline choreography in each `cmd_*` function*: Rejected because `on`, `off`, and `set` already had different seam placement (`main()` vs command body) and duplicated rollback/config logic.

## 4. Mock-Root Test Harness & Coverage Gaps

- **Decision**: Parameterize `setup_env <name> [backend]` where `backend` is one of `all` (default for uninstall/legacy tests), `openresolv`, `NetworkManager`, `systemd-resolved`, or `none`. Add focused tests for:
  - `sync-shared.sh --check` (zero generated-block drift)
  - Uninstall parity (same fixture run through `dns uninstall` and `linux/uninstall.sh` for dry-run, clean removal, unrelated-file preservation, and failure exit/hints)
  - Signal rollback (`SIGTERM` during simulated slow backend apply/verify → restores previous DNS and exits `9`)
  - `systemd-resolved` default-interface switch (`eth0` → `wlan0` reverts `eth0` and records `INTERFACE=wlan0`)
  - Malformed/partial config recovery (missing `=`, unknown keys, empty `SERVERS=`, quoted invalid IPs)
- **Rationale**:
  - Removes brittle `rm -f "$tdir/bin/..."` surgery from backend tests.
  - Covers every failure seam identified in the architecture review while staying strictly inside isolated temporary directories.
- **Alternatives considered**:
  - *Adding a third-party Bash test framework (e.g., bats)*: Rejected to keep zero external dependencies and stay consistent with the repo's existing standalone test runner.

## 5. Root Launchers (`install` and `uninstall`)

- **Decision**: Leave root `install` and `uninstall` independent with no shared remote script.
- **Rationale**: Both files are pinned as independent `curl | bash` entry points (~30 lines each). Extracting shared code would introduce an extra remote fetch with no leverage gain.
