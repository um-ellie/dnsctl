---
description: "Task list for Architecture & Reliability Fixes"
---

# Tasks: Architecture & Reliability Fixes

**Input**: Design documents from `/specs/009-architecture-reliability-fixes/`  
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contract.md`

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., `US1`, `US2`, `US3`, `US4`)
- Exact file paths are included in every task description.

---

## Phase 1: Setup (Baseline Verification)

**Purpose**: Confirm the existing test suite passes before making any changes.

- [X] T001 Run baseline Linux isolated mock-root test suite via `bash linux/tests/test_dnsctl.sh`

---

## Phase 2: User Story 1 - Separate Custom DNS Configuration and Activation with Safe Rollback (Priority: P1) 🎯 MVP

**Goal**: Keep `dns-set` (save personal DNS) and `dns-on` (enable saved DNS) strictly separated, and keep `ROLLBACK_ARMED=1` across `cmd_set` config persistence on Linux so signals during save roll back applied DNS.

**Independent Test**: Run `dns-set` when off (stays off), run `dns-on <ip>` (exits 1), and simulate `SIGTERM` during `cmd_set` config write when active (rolls back active DNS).

### Implementation for User Story 1

- [X] T002 [US1] Keep `ROLLBACK_ARMED=1` across `write_atomic "$CONF_FILE"` in `cmd_set` and disarm only after config write succeeds (updating `Saved DNS Configuration` per `data-model.md`) in `linux/bin/dnsctl`
- [X] T003 [P] [US1] Ensure `cmd_on` / `Cmd-On` explicitly reject positional arguments with a clear usage error reminding users to run `dns-set` first in `linux/bin/dnsctl` and `windows/bin/dnsctl.ps1`
- [X] T004 [P] [US1] Add tests for `dns-on <ip>` rejection and `cmd_set` signal-safe rollback during config write in `linux/tests/test_dnsctl.sh` and `windows/tests/test_dnsctl.ps1`

**Checkpoint**: User Story 1 is complete and independently testable via `bash linux/tests/test_dnsctl.sh`.

---

## Phase 3: User Story 2 - Accurate Resolver Verification and Fast Status Checks (Priority: P1)

**Goal**: Probe through the active system resolver in `verify_lookup` (removing `dig @$server` bypass), cap `dns-status` lookup timeout at 1 second on Linux and Windows, and add `dns-status --fast`.

**Independent Test**: Simulate broken `/etc/resolv.conf` wiring while `dig` would succeed and verify `dns-on` rolls back; run `dns-status` with unreachable DNS and verify ≤1s lookup timeout and `--fast` skipping.

### Implementation for User Story 2

- [X] T005 [US2] Remove the `dig @"$server"` bypass from `verify_lookup` so Linux verification always probes the active system resolver (`resolvectl query` or `getent hosts`) in `linux/bin/dnsctl`
- [X] T006 [US2] Cap `cmd_status` lookup probe at `timeout 1` and add `--fast` flag (printing `Lookup     : skipped`) in `linux/bin/dnsctl`
- [X] T007 [P] [US2] Bound `Cmd-Status` lookup probe to 1 second (`Test-DnsLookup -TimeoutMs 1000` / `-QuickTimeout` fallback preserving mocks) and add `--fast` flag in `windows/bin/dnsctl.ps1`
- [X] T008 [P] [US2] Add tests for resolver-wiring failure rollback, `dns-status --fast`, and 1s `dns-status` timeout in `linux/tests/test_dnsctl.sh` and `windows/tests/test_dnsctl.ps1`

**Checkpoint**: User Stories 1 and 2 pass independently.

---

## Phase 4: User Story 3 - Reliable Network Interface Switching Across Platforms (Priority: P2)

**Goal**: Handle `systemd-resolved` active-route interface switches on Linux, fix Windows `state.json` desync when an adapter switch fails after reverting the prior adapter, and unify Windows `Apply-AdapterDns` / `Restore-AdapterDns`.

**Independent Test**: Switch active default-route interface while `dnsctl` is `on` and verify prior interface is reverted and new interface is updated; on Windows failed adapter switch, verify `state.json` is cleared and `dns-status` reports `off`.

### Implementation for User Story 3

- [X] T009 [US3] Update `systemd-resolved` `backend_apply` to compare `RESOLVED_STATE` `INTERFACE` against `resolved_default_iface` and revert the old interface when the active route changes (updating `Active DNS State` per `data-model.md`) in `linux/bin/dnsctl`
- [X] T010 [P] [US3] Clear `$StateFile` in `$rollback` when `$adapterChanged` is true so failed adapter switches leave `dns-status` reporting `off` (updating `Active DNS State` per `data-model.md`) in `windows/bin/dnsctl.ps1`
- [X] T011 [P] [US3] Unify `Apply-AdapterDns` and `Restore-AdapterDns` into a single `Set-AdapterDnsState` helper in `windows/bin/dnsctl.ps1`
- [X] T012 [P] [US3] Add tests for `systemd-resolved` route-switch revert/apply in `linux/tests/test_dnsctl.sh` and Windows adapter-switch failure state clearing in `windows/tests/test_dnsctl.ps1`

**Checkpoint**: User Stories 1, 2, and 3 pass independently.

---

## Phase 5: User Story 4 - Consolidated Backend Handling, Presets, and CLI Option Parsing (Priority: P3)

**Goal**: Consolidate Linux backend operations behind a clean `backend_*` seam, remove duplicated state path definitions in `linux/uninstall.sh`, and drive presets and CLI flags from a single source of truth on Linux and Windows.

**Independent Test**: Run `dnsctl presets`, `--help` on all subcommands, and `uninstall.sh` tests with zero regressions.

### Implementation for User Story 4

- [X] T013 [US4] Consolidate Linux backend operations (`openresolv`, `NetworkManager`, `systemd-resolved`) cleanly behind the `backend_*` interface in `linux/bin/dnsctl`
- [X] T014 [US4] Eliminate duplicated state/config path definitions in `linux/uninstall.sh` by delegating cleanup to `dnsctl` when present (keeping minimal fallback only when `dnsctl` is absent) in `linux/bin/dnsctl` and `linux/uninstall.sh`
- [X] T015 [P] [US4] Drive `cmd_presets` / `Cmd-Presets` and help text from a single ordered `DNS Preset` list (`data-model.md`) and centralize common flag parsing in `linux/bin/dnsctl` and `windows/bin/dnsctl.ps1`

**Checkpoint**: All 4 user stories are complete and independently testable.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Final syntax, regression, and quickstart validation.

- [X] T016 Run full Linux test suite (`bash linux/tests/test_dnsctl.sh`) and syntax checks (`bash -n linux/bin/dnsctl linux/uninstall.sh`)
- [X] T017 Verify Windows script syntax if `pwsh` is available, and validate all scenarios in `specs/009-architecture-reliability-fixes/quickstart.md`

---

## Dependencies & Execution Order

- **Phase 1 (Setup)**: No dependencies.
- **Phase 2 (US1)** & **Phase 3 (US2)**: Both P1; can proceed sequentially on `linux/bin/dnsctl`, while Windows tasks (`T003`, `T007`) can run in parallel with Linux tasks.
- **Phase 4 (US3)** & **Phase 5 (US4)**: Depend on US1/US2 edits to `linux/bin/dnsctl` and `windows/bin/dnsctl.ps1` to avoid merge conflicts; Windows and Linux tasks within each phase marked `[P]` can run in parallel.
- **Phase 6 (Polish)**: Depends on all prior phases.

## Implementation Strategy

* **MVP First**: Complete Phase 1 + Phase 2 (US1) + Phase 3 (US2) for immediate reliability, resolver accuracy, and `dns-status` latency wins.
* **Incremental Delivery**: Add Phase 4 (US3) for interface-switching reliability, then Phase 5 (US4) for backend/preset consolidation, verifying `bash linux/tests/test_dnsctl.sh` at every checkpoint.
