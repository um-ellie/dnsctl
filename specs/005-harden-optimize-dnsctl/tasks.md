---

description: "Task list for hardening and optimizing dnsctl reliability, performance, and simplicity"
---

# Tasks: Harden and Optimize dnsctl Reliability, Performance, and Simplicity

**Input**: Design documents from `/specs/005-harden-optimize-dnsctl/`
**Prerequisites**: [plan.md](file:///home/ellie/Documents/Projects/dnsctl/specs/005-harden-optimize-dnsctl/plan.md), [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/005-harden-optimize-dnsctl/spec.md), [research.md](file:///home/ellie/Documents/Projects/dnsctl/specs/005-harden-optimize-dnsctl/research.md), [data-model.md](file:///home/ellie/Documents/Projects/dnsctl/specs/005-harden-optimize-dnsctl/data-model.md), [cli-contract.md](file:///home/ellie/Documents/Projects/dnsctl/specs/005-harden-optimize-dnsctl/contracts/cli-contract.md)

**Tests**: Included per `spec.md` (SC-005) and `quickstart.md` validation scenarios.

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3, US4)
- Include exact file paths in descriptions

---

## Phase 1: Setup (Baseline Verification)

**Purpose**: Establish baseline test health before modifying either platform implementation

- [X] T001 Run existing Linux test suite to confirm 76/76 baseline pass in `linux/tests/test_dnsctl.sh`
- [X] T002 [P] Review Windows test harness structure and mock cmdlets in `windows/tests/test_dnsctl.ps1`

---

## Phase 2: Foundational (Shared CLI Option & Environment Parsing)

**Purpose**: Core verification option parsing (`--no-verify` and `DNSCTL_TEST_DOMAIN` per `data-model.md` `Verification Options`) required by multiple user stories

**⚠️ CRITICAL**: Must be in place before US1/US2 verification changes

- [X] T003 Add `DNSCTL_TEST_DOMAIN` env override (default `example.com`) and `--no-verify` flag parsing for `on`/`set` per `data-model.md` (`Verification Options`) in `linux/bin/dnsctl`
- [X] T004 [P] Add `DNSCTL_TEST_DOMAIN` env override (default `example.com`) and `--no-verify` flag parsing for `on`/`set` per `data-model.md` (`Verification Options`) in `windows/bin/dnsctl.ps1`

**Checkpoint**: Foundation ready — user story implementation can now proceed in parallel across Linux and Windows.

---

## Phase 3: User Story 1 - Reliable DNS Switching, Rollback, and Configuration Consistency (Priority: P1) 🎯 MVP

**Goal**: Independent IPv4/IPv6 restoration and isolation on Windows, atomic config-and-state sync on Linux `cmd_set`, and direct DNS lookup verification with configurable/skippable checks.

**Independent Test**: Run mixed static-IPv4/DHCP-IPv6 restore and IPv4-only isolation tests on Windows, config-write failure rollback test on Linux, and `--no-verify` / `DNSCTL_TEST_DOMAIN` tests on both platforms.

### Tests for User Story 1

- [X] T005 [P] [US1] Add tests for `cmd_set` config-write failure rollback, `--no-verify`, `DNSCTL_TEST_DOMAIN`, and direct lookup verification in `linux/tests/test_dnsctl.sh`
- [X] T006 [P] [US1] Add tests for mixed static IPv4 + DHCP IPv6 restore, IPv4-only clearing prior IPv6, `--no-verify`, and `DNSCTL_TEST_DOMAIN` in `windows/tests/test_dnsctl.ps1`

### Implementation for User Story 1

- [X] T007 [P] [US1] Fix `Restore-AdapterDns` to reset DHCP first and re-apply static families per `data-model.md` (`Adapter / Manager Snapshot.prior_ipv4`, `Adapter / Manager Snapshot.prior_ipv6`) without clobbering IPv4 in `windows/bin/dnsctl.ps1`
- [X] T008 [US1] Update `Apply-AdapterDns` to reset stale servers on the unused IP family when applying IPv4-only or IPv6-only servers in `windows/bin/dnsctl.ps1`
- [X] T009 [P] [US1] Update `cmd_set` to roll back active DNS changes if `write_atomic "$CONF_FILE"` fails per `data-model.md` (`DNS Configuration`) in `linux/bin/dnsctl`
- [X] T010 [US1] Update `verify_lookup` to prefer direct DNS resolution (`resolvectl query` / `dig` / `nslookup` against applied server) with `getent` fallback and respect `--no-verify` in `linux/bin/dnsctl`
- [X] T011 [US1] Update `Invoke-ApplyAndVerify` and `Test-DnsLookup` to use `$TestDomain` (`DNSCTL_TEST_DOMAIN`) and respect `--no-verify` in `windows/bin/dnsctl.ps1`

**Checkpoint**: User Story 1 is independently functional and testable on both Linux and Windows.

---

## Phase 4: User Story 2 - Fast, Low-Overhead Execution and Verification (Priority: P2)

**Goal**: Short progressive backoff on lookup verification (<4s failure/rollback) and in-invocation caching of backend/adapter queries.

**Independent Test**: Measure failed `verify_lookup` duration (<4s) and verify single-invocation backend/adapter query counts in mock harnesses.

### Tests for User Story 2

- [X] T012 [P] [US2] Add test verifying lookup failure backoff completes under 4 seconds and `resolvconf -l` is not called redundantly in `linux/tests/test_dnsctl.sh`
- [X] T013 [P] [US2] Add test verifying `Cmd-Status` queries `Get-DnsClientServerAddress` once and `Test-DnsLookup` uses progressive backoff in `windows/tests/test_dnsctl.ps1`

### Implementation for User Story 2

- [X] T014 [P] [US2] Replace fixed 1s sleeps with progressive backoff (`0.2s`, `0.5s`) and 2s timeout in `verify_lookup` per `data-model.md` (`Verification Options`) in `linux/bin/dnsctl`
- [X] T015 [US2] Cache `resolvconf -l "$RESOLVCONF_IFACE"` output in `_CACHED_RESOLVCONF_OUT` (invalidated on `backend_apply`/`backend_remove`) in `linux/bin/dnsctl`
- [X] T016 [P] [US2] Replace fixed 1s sleeps with progressive backoff (`200ms`, `500ms`) in `Test-DnsLookup` and consolidate `Get-DnsClientServerAddress` to one call in `Cmd-Status` in `windows/bin/dnsctl.ps1`

**Checkpoint**: User Stories 1 and 2 both pass independently.

---

## Phase 5: User Story 3 - Broader System Compatibility and Preset Discovery (Priority: P3)

**Goal**: Support `systemd-resolved` (`resolvectl`) on Linux and add `dnsctl presets` discovery command on both platforms.

**Independent Test**: Test `systemd-resolved` backend detection, apply, status, rollback, and `off` via mock `resolvectl`/`ip` in Linux tests, and verify `dnsctl presets` output on both platforms.

### Tests for User Story 3

- [X] T017 [P] [US3] Add tests for `systemd-resolved` (`resolvectl`) detection, apply, rollback, status, off, and `dnsctl presets` output in `linux/tests/test_dnsctl.sh`
- [X] T018 [P] [US3] Add test for `dnsctl presets` output and help text in `windows/tests/test_dnsctl.ps1`

### Implementation for User Story 3

- [X] T019 [P] [US3] Implement `systemd-resolved` (`resolvectl`) backend detection, per-link apply/revert, and `/run/dnsctl.resolved.state` rollback per `data-model.md` (`Adapter / Manager Snapshot`) in `linux/bin/dnsctl`
- [X] T020 [US3] Add `presets` subcommand and preset IP listing in `print_help` per `data-model.md` (`Built-in Preset`) in `linux/bin/dnsctl`
- [X] T021 [P] [US3] Add `presets` subcommand and preset IP listing in `Show-Help` per `data-model.md` (`Built-in Preset`) in `windows/bin/dnsctl.ps1`

**Checkpoint**: All Linux and Windows compatibility and preset discovery features are independently testable.

---

## Phase 6: User Story 4 - Simplified Maintenance, Elevation, and IP Validation (Priority: P4)

**Goal**: Consolidate Windows `.cmd` wrappers, harden `Invoke-Elevated` stream/exit-code handling, and support IPv4-mapped IPv6 validation on Linux.

**Independent Test**: Verify `install.ps1` generates all 5 `.cmd` shortcuts from a single `dnsctl.cmd`, verify `Invoke-Elevated` preserves exit codes and separates stdout/stderr, and verify `::ffff:1.1.1.1` passes validation on Linux.

### Tests for User Story 4

- [X] T022 [P] [US4] Add tests for IPv4-mapped IPv6 addresses (e.g., `::ffff:1.1.1.1` valid, `::ffff:999.1.1.1` invalid) in `linux/tests/test_dnsctl.sh`
- [X] T023 [P] [US4] Add test verifying `windows/install.ps1` generates `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, `dns-status.cmd` from `dnsctl.cmd` in `windows/tests/test_dnsctl.ps1`

### Implementation for User Story 4

- [X] T024 [P] [US4] Extend `is_valid_ipv6` to validate trailing dotted-quad IPv4-mapped IPv6 addresses per `data-model.md` (`DNS Configuration`) in `linux/bin/dnsctl`
- [X] T025 [P] [US4] Refactor `Invoke-Elevated` to use `-EncodedCommand` and separate stdout/stderr capture without `*>` stream merging in `windows/bin/dnsctl.ps1`
- [X] T026 [US4] Update `windows/install.ps1` to generate `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, and `dns-status.cmd` from `windows/wrappers/dnsctl.cmd` (or invocation-aware wrapper) and remove redundant wrapper files `windows/wrappers/dns-on.cmd`, `windows/wrappers/dns-off.cmd`, `windows/wrappers/dns-set.cmd`, `windows/wrappers/dns-status.cmd`

**Checkpoint**: All 4 user stories are complete and independently testable.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Documentation, full regression verification, and quickstart validation

- [X] T027 [P] Update CLI usage, `--no-verify`, `DNSCTL_TEST_DOMAIN`, `presets`, and `systemd-resolved` documentation in `README.md`
- [X] T028 Run full Linux test suite (`bash linux/tests/test_dnsctl.sh`) and verify all tests pass
- [X] T029 Run `quickstart.md` validation scenarios and verify zero regressions

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies — start immediately.
- **Foundational (Phase 2)**: Depends on Phase 1 — blocks US1/US2 verification flag handling.
- **User Stories (Phase 3–6)**: Depend on Phase 2; Linux (`linux/bin/dnsctl`) and Windows (`windows/bin/dnsctl.ps1`) tasks within each story can run in parallel (`[P]`), while edits to the same script file should be ordered sequentially (`T009 → T010 → T014 → T015 → T019 → T020 → T024` for Linux; `T007 → T008 → T011 → T016 → T021 → T025` for Windows).
- **Polish (Phase 7)**: Depends on Phases 3–6.

### Parallel Opportunities

- Linux and Windows implementation tasks in every story (`[P]`) touch completely separate files (`linux/bin/dnsctl` vs. `windows/bin/dnsctl.ps1`) and can be developed in parallel.
- Test tasks (`T005`/`T006`, `T012`/`T013`, `T017`/`T018`, `T022`/`T023`) can be written in parallel across platforms.

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 (Setup) and Phase 2 (Foundational).
2. Complete Phase 3 (User Story 1: IPv4/IPv6 isolation & restore, config/state sync, direct lookup verification).
3. **STOP and VALIDATE**: Run Linux and Windows test suites to verify zero regressions and full US1 coverage.

### Incremental Delivery

1. US1 (Reliability & Safety) → Validate
2. US2 (Performance & Caching) → Validate
3. US3 (`systemd-resolved` & `presets`) → Validate
4. US4 (Wrapper consolidation, elevation, IPv6 parity) → Validate
5. Phase 7 (README + full quickstart validation)
