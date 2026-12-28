# Tasks: Transactional DNS Manager Switching (`v1.0.1`)

**Input**: Design documents from `specs/020-transactional-manager-switch/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contracts.md`, `quickstart.md`

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Regression Tests First (Red Phase)

- [X] T001 [US1] Add cross-manager switch rollback regression tests covering apply failure, lookup failure, config write failure, and signal interruption (`SIGTERM`) in `linux/tests/test_dns.sh`
- [X] T002 [US2] Add regression test for failed cross-manager restore (explicit failure message, no false rollback claim, manual recovery command printed) in `linux/tests/test_dns.sh`
- [X] T003 Run `bash linux/tests/test_dns.sh` and confirm the new regression tests fail before implementing the fix

## Phase 2: Transactional Switch Implementation (Green Phase)

- [X] T004 [US1] Move stale other-manager removal into `run_apply_transaction()` with snapshotting (`PREV_MGRS`, `PREV_MGR_SERVERS`, `PREV_RES_STATE_BODY`, `SWITCH_TARGET_REMOVED`) and update `rollback()` / `on_signal()` / error handlers to restore prior managers and print exact recovery hints on failure in `linux/bin/dns`
- [X] T005 [US1] Remove pre-transaction `clear_other_active_backends` calls from `cmd_on` and `cmd_set` in `linux/bin/dns`

## Phase 3: Bump Release to `v1.0.1` (Do NOT Move `v1.0.0`)

- [X] T006 [P] [US3] Bump `DNS_VERSION="v1.0.1"` in `linux/bin/dns` and `DEFAULT_REF="v1.0.1"` in `install` and `uninstall`
- [X] T007 [P] [US3] Update `v1.0.0` release references to `v1.0.1` in `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`
- [X] T008 [US3] Update version and default release tag assertions from `v1.0.0` to `v1.0.1` in `linux/tests/test_dns.sh`

## Phase 4: Verification

- [X] T009 Run `bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh`, run `bash linux/tests/test_dns.sh` confirming 0 failures, and verify `v1.0.0` tag is untouched
