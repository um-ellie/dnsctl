# Tasks: Fix State Reporting, Elevation, Lookup, and Interruption Reliability

**Input**: Design documents from `specs/016-fix-state-reliability/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contracts.md`, `quickstart.md`

**Tests**: Regression tests are explicitly required by the feature specification (must fail before the fix and pass after).

**Organization**: Tasks are grouped by user story, with regression tests written and verified failing before implementation in `linux/bin/dns`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (`[US1]`, `[US2]`, `[US3]`, `[US4]`)
- Include exact file paths in descriptions

## Phase 1: Regression Tests First (Red Phase)

**Purpose**: Add isolated mock-root regression tests for all 4 problems and confirm they fail against the unfixed `linux/bin/dns`.

- [X] T001 [US1] Add cross-manager override regression tests (`status` and `off` when `openresolv` is installed while `NetworkManager` / `systemd-resolved` hold active overrides, multiple simultaneous overrides, and non-zero exit with manual recovery command on failure) in `linux/tests/test_dns.sh`
- [X] T002 [US2] Add `sudo` allowlist env preservation regression tests (`DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, `DNS_ROOT` forwarded only when set; unrelated env var NOT forwarded) in `linux/tests/test_dns.sh`
- [X] T003 [US3] Add direct `dig` lookup regression tests (dead server fails even when `getent` succeeds; 1 of 2 answering passes; timeout is `3`s) and indirect fallback note test (when `dig` is absent) in `linux/tests/test_dns.sh`
- [X] T004 [US4] Add honest interruption & rollback failure regression tests (nothing changed before arming, restored on rollback success, failed to restore + manual recovery command on rollback failure) in `linux/tests/test_dns.sh`
- [X] T005 Run `bash linux/tests/test_dns.sh` and verify the new regression tests fail before implementing the fixes

---

## Phase 2: User Story 1 - Cross-Manager Override Discovery and Cleanup (Priority: P1) 🎯 MVP

**Goal**: Ensure `dns status`, `dns off`, and `dns uninstall` inspect all supported DNS managers and report honestly with manual recovery commands on failure.

- [X] T006 [US1] Add `list_active_backends()` and `backend_recovery_hint()` helpers and update `cmd_off`, `cmd_status`, and `run_uninstall` in `linux/bin/dns` to discover, report, and clear active overrides across all supported managers (`openresolv`, `NetworkManager`, `systemd-resolved`)

---

## Phase 3: User Story 2 - Preserve User Settings Across Privilege Elevation (Priority: P1)

**Goal**: Preserve only allowlisted tool environment variables across `sudo` re-exec.

- [X] T007 [US2] Update `maybe_elevate()` in `linux/bin/dns` to forward only set variables from `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, and `DNS_ROOT` via `sudo -- env ...`

---

## Phase 4: User Story 3 - Direct Server Lookup Verification & 3-Second Timeout (Priority: P2)

**Goal**: Query configured servers directly with optional `dig`, fall back to system lookup with an explicit indirect notice when `dig` is absent, and use a 3-second default timeout.

- [X] T008 [US3] Set `LOOKUP_TIMEOUT=3`, update `check_lookup()` to query configured servers directly with `dig +time=3 +tries=1 @<server>` when available (succeeding if at least one answers), fall back to system lookup with `LAST_LOOKUP_METHOD="indirect"` otherwise, and surface `(indirect)` in `cmd_on`, active `cmd_set`, and `cmd_status` in `linux/bin/dns`

---

## Phase 5: User Story 4 - Honest Interruption & Rollback Reporting (Priority: P2)

**Goal**: Report exact interruption and rollback outcomes (nothing changed, restored, or restore failed with a manual recovery command).

- [X] T009 [US4] Update `on_signal()` and the post-apply config-write rollback branch in `run_apply_transaction()` in `linux/bin/dns` to report exact outcome (`nothing changed`, `previous DNS restored`, or `failed to restore previous DNS` + `backend_recovery_hint`)

---

## Phase 6: Documentation & Verification (Green Phase)

**Purpose**: Confirm all tests pass and update Linux docs to match.

- [X] T010 [P] Update `docs/linux.md` to document cross-manager `status`/`off`, allowlisted `sudo` env vars, optional `dig` direct check + 3s timeout, and honest interruption messages
- [X] T011 [P] Update `docs/linux.fa.md` to match `docs/linux.md`
- [X] T012 Run `bash -n linux/bin/dns linux/tests/test_dns.sh` and `bash linux/tests/test_dns.sh` and confirm 100% pass with 0 failures

---

## Dependencies & Execution Order

- **Phase 1 (T001–T005)**: Write all regression tests and verify red phase first.
- **Phases 2–5 (T006–T009)**: Implement sequentially in `linux/bin/dns`.
- **Phase 6 (T010–T012)**: Docs T010 and T011 run in parallel; T012 validates everything green.
