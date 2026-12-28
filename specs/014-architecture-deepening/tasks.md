---

description: "Actionable, dependency-ordered task list for 014-architecture-deepening"
---

# Tasks: Architecture Deepening and Consistency Improvements

**Input**: Design documents from `/specs/014-architecture-deepening/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [internal-architecture-contract.md](contracts/internal-architecture-contract.md), [quickstart.md](quickstart.md)

**Tests**: Test tasks are included because User Story 4 and `spec.md` explicitly require automated verification of uninstall parity, sync drift, signal rollback, `systemd-resolved` interface switching, and malformed configs.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Maps task to its user story (`US1`–`US5`)
- Every task includes exact repository file paths

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Create the maintainer-only directories for the single-source module and sync script

- [X] T001 Create `linux/lib/` and `linux/scripts/` directories for the canonical shared module and deterministic sync tool

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Establish the canonical artifact inventory, invoker-home context, openresolv detection, and sync/drift tooling that US1–US4 depend on

**⚠️ CRITICAL**: Complete this phase before starting User Story 1–4 implementation

- [X] T002 Create `linux/lib/shared.sh` defining the canonical Artifact Inventory (`data-model.md`: Artifact Inventory — `CURRENT_CLI_NAME`, `LEGACY_CLI_NAMES`, `RESOLVCONF_IFACE`, `LEGACY_RESOLVCONF_IFACE`, `NM_DROPIN_NAME`, `LEGACY_NM_DROPIN_NAME`, `RESOLVED_STATE_NAME`, `LEGACY_RESOLVED_STATE_NAME`, `LOCK_NAME`, `LEGACY_LOCK_NAME`, `LEGACY_CONF_NAME`), `resolve_invoker_home` (`data-model.md`: Invoker Home Context — `INVOKER_HOME`, `INVOKER_UID`, `INVOKER_GID`), `is_openresolv_available`, `openresolv_iface_active`, `shared_trim`, `shared_read_kv`, `shared_path_present`, `shared_run_priv`, and `run_uninstall`
- [X] T003 Create `linux/scripts/sync-shared.sh` supporting default sync mode and `--check` drift-detection mode to embed `# BEGIN GENERATED: ...` / `# END GENERATED: ...` blocks from `linux/lib/shared.sh` into `linux/bin/dns`, `linux/uninstall.sh`, and `linux/install.sh` (per `contracts/internal-architecture-contract.md`)
- [X] T004 Make `linux/scripts/sync-shared.sh` executable and verify syntax with `bash -n linux/lib/shared.sh linux/scripts/sync-shared.sh`

**Checkpoint**: Canonical shared source and deterministic sync script are ready

---

## Phase 3: User Story 1 - Identical, Drift-Free Uninstall Behavior Across Entry Points (Priority: P1) 🎯 MVP

**Goal**: Eliminate duplicated uninstall logic and artifact lists across `linux/bin/dns`, `linux/uninstall.sh`, and `linux/install.sh` while keeping all three scripts standalone and `curl | bash` compatible

**Independent Test**: Run `bash linux/scripts/sync-shared.sh --check` and execute both `dns uninstall` and `linux/uninstall.sh` against identical mock fixtures (dry-run, clean removal, missing binary, unrelated-file preservation, and partial failure)

### Implementation for User Story 1

- [X] T005 [P] [US1] Replace hand-maintained legacy artifact list in `linux/install.sh` with a `# BEGIN GENERATED: legacy-artifacts` / `# END GENERATED: legacy-artifacts` block sourced from `linux/lib/shared.sh`
- [X] T006 [P] [US1] Refactor `linux/uninstall.sh` into a thin standalone wrapper that parses `--dry-run`/`-h`/`--help`, embeds the `# BEGIN GENERATED: shared-uninstall` / `# END GENERATED: shared-uninstall` block from `linux/lib/shared.sh`, resolves `BIN_DIR`/`CONFIG_DIR` via `resolve_invoker_home`, and invokes `run_uninstall`
- [X] T007 [US1] Replace duplicated `cmd_uninstall` internals, `resolve_invoker_home` logic in `init_user_paths`, and repeated openresolv checks in `linux/bin/dns` with the `# BEGIN GENERATED: shared-uninstall` / `# END GENERATED: shared-uninstall` block from `linux/lib/shared.sh`
- [X] T008 [US1] Run `bash linux/scripts/sync-shared.sh` and confirm `bash linux/scripts/sync-shared.sh --check` exits `0` across `linux/install.sh`, `linux/uninstall.sh`, and `linux/bin/dns`

**Checkpoint**: User Story 1 complete — single authoritative uninstall engine and artifact inventory with zero runtime dependencies

---

## Phase 4: User Story 2 - Consistent DNS Manager Behavior and Lookup Verification (Priority: P2)

**Goal**: Collapse the 7 shallow backend forwarding functions into a single `backend_op` seam and move lookup verification inside each backend adapter so `cmd_status` and activation share identical lookup semantics

**Independent Test**: Verify `dns on`, `dns set`, `dns status`, `dns status --fast`, and `dns off` work identically for each of `openresolv`, `NetworkManager`, and `systemd-resolved` without `$BACKEND` branching outside the backend module

### Implementation for User Story 2

- [X] T009 [US2] Add `verify_lookup` operation to `_backend_openresolv`, `_backend_nm`, and `_backend_resolved` in `linux/bin/dns` (`data-model.md`: DNS Manager Adapter — `verify_lookup <domain>`), using `resolvectl query` on `systemd-resolved` when `ROOT` is empty and `getent hosts` otherwise
- [X] T010 [US2] Replace the 7 single-line forwarding functions (`backend_status`, `backend_legacy_status`, `backend_active_servers`, `backend_override_path`, `backend_apply`, `backend_remove`, `backend_remove_legacy`) in `linux/bin/dns` with a single `backend_op <op> [args...]` function, and reuse canonical `is_openresolv_available` inside `detect_backend`
- [X] T011 [US2] Introduce `check_lookup <attempts>` in `linux/bin/dns` calling `backend_op verify_lookup "$TEST_DOMAIN"` with progressive backoff (`0.2s`, `0.5s`) and update both `apply_and_verify` (`check_lookup 3`) and `cmd_status` (`check_lookup 1` unless `--fast`) to use it without reading `$BACKEND` directly

**Checkpoint**: User Story 2 complete — deep backend module with lookup parity between status and activation

---

## Phase 5: User Story 3 - Safe, Atomic DNS Mutation Lifecycle (Priority: P2)

**Goal**: Unify elevation, locking, path re-initialization, prior-state snapshotting, signal-safe rollback, and post-apply config persistence into one invariant-preserving transaction flow across `on`, `off`, and active `set`

**Independent Test**: Run `on`, `off`, inactive `set`, and active `set` across unprivileged elevation, lock contention, apply failure, lookup failure, symlink write failure, and signal interruption; verify prior DNS state is always preserved or restored

### Implementation for User Story 3

- [X] T012 [US3] Implement `enter_mutation_context` (encapsulating `maybe_elevate`, `acquire_lock`, and `init_user_paths`) and `run_apply_transaction` (encapsulating `PREV_ACTIVE`/`PREV_SERVERS` snapshot, `ROLLBACK_ARMED` arm/auto-disarm, `backend_op apply`, `check_lookup 3`, and optional post-apply hook per `data-model.md`: Mutation Transaction State) in `linux/bin/dns`
- [X] T013 [US3] Update `cmd_on`, `cmd_off`, and `cmd_set` in `linux/bin/dns` to enter through `enter_mutation_context` / `run_apply_transaction`, move `off`'s elevation and locking out of `main()` so `main()` is strictly a command router, and extract a single `save_config_and_report` helper to eliminate the duplicated inactive `write_user_config` branch in `cmd_set`

**Checkpoint**: User Story 3 complete — all DNS mutations follow one uniform transaction seam

---

## Phase 6: User Story 4 - Reliable, Comprehensive Verification Harness (Priority: P3)

**Goal**: Parameterize mock-root setup per DNS manager and add automated verification for sync drift, uninstall parity, signal rollback, `systemd-resolved` interface switching, and malformed configuration recovery

**Independent Test**: Execute `bash linux/tests/test_dns.sh` and confirm all 140 baseline assertions plus every new test pass with zero host modifications

### Implementation for User Story 4

- [X] T014 [US4] Parameterize `setup_env <name> [backend]` in `linux/tests/test_dns.sh` to install only the requested simulated manager (`openresolv`, `NetworkManager`, `systemd-resolved`, `all`, or `none`) and update backend tests to use it instead of manual `rm -f` calls
- [X] T015 [US4] Add `test_shared_sync_check` calling `bash linux/scripts/sync-shared.sh --check` and `test_uninstall_parity` asserting identical removal, preservation, dry-run, and failure-reporting outcomes between `dns uninstall` and `linux/uninstall.sh` on identical fixtures in `linux/tests/test_dns.sh`
- [X] T016 [US4] Add `test_signal_rollback` (sending `SIGTERM` during a simulated slow mutation and asserting rollback + exit `9`), `test_resolved_interface_switch` (`eth0` → `wlan0` reverting `eth0` and recording `INTERFACE=wlan0`), and `test_malformed_config_recovery` (missing `=`, unknown keys, empty `SERVERS=`, quoted invalid IPs) in `linux/tests/test_dns.sh`

**Checkpoint**: User Story 4 complete — isolated test harness covers all identified failure seams and parity guarantees

---

## Phase 7: User Story 5 - Keep Independent Remote Launchers Minimal (Priority: P4)

**Goal**: Confirm root `install` and `uninstall` launchers remain unchanged, self-contained, and free of extra network fetches

**Independent Test**: Existing root-launcher tests in `linux/tests/test_dns.sh` pass confirming non-Linux rejection and simulated `curl | bash` execution with no additional fetches

- [X] T017 [US5] Verify `install` and `uninstall` remain unmodified and confirm `test_root_launchers` passes in `linux/tests/test_dns.sh`

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Final syntax, drift, and full-suite validation per `quickstart.md`

- [X] T018 Run full validation from `specs/014-architecture-deepening/quickstart.md`: `bash -n` on all scripts, `bash linux/scripts/sync-shared.sh --check`, and `bash linux/tests/test_dns.sh`
- [X] T019 Confirm clean `git status` and `git diff --stat` with no leftover temporary files or unintended modifications outside feature scope

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies
- **Phase 2 (Foundational)**: Depends on Phase 1 — blocks US1, US2, US3, US4
- **Phase 3 (US1 - Uninstall & Artifact Inventory)**: Depends on Phase 2
- **Phase 4 (US2 - Backend Seam & Lookup Parity)**: Depends on Phase 3 (reuses embedded `is_openresolv_available` in `linux/bin/dns`)
- **Phase 5 (US3 - Mutation Transaction)**: Depends on Phase 4 (builds on `backend_op` and `check_lookup` in `linux/bin/dns`)
- **Phase 6 (US4 - Test Harness & Coverage Gaps)**: Depends on Phases 3–5 (tests the deepened architecture)
- **Phase 7 (US5 - Root Launchers)**: Verification only, runs alongside Phase 6/8
- **Phase 8 (Polish)**: Depends on all desired phases being complete

### Parallel Opportunities

- In **Phase 3 (US1)**, `T005` (`linux/install.sh`) and `T006` (`linux/uninstall.sh`) edit different files and can run in parallel before `T007` and `T008`.
- `T009`, `T010`, `T011` and `T012`, `T013` all edit `linux/bin/dns` and should run sequentially.
- `T014`, `T015`, `T016` all edit `linux/tests/test_dns.sh` and should run sequentially in order.

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 (Setup) + Phase 2 (Foundational)
2. Complete Phase 3 (User Story 1 — unified uninstall & artifact inventory)
3. Validate `sync-shared.sh --check` and baseline `linux/tests/test_dns.sh`

### Full Delivery

4. Complete Phase 4 (US2 — backend seam & lookup parity)
5. Complete Phase 5 (US3 — mutation transaction lifecycle)
6. Complete Phase 6 (US4 — parameterized test harness & new failure-seam tests)
7. Complete Phase 7 (US5 — verify root launchers unchanged) + Phase 8 (Polish & validation)
