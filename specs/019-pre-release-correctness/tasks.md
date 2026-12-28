# Tasks: Pre-Release Correctness Fixes

**Input**: Design documents from `specs/019-pre-release-correctness/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contracts.md`, `quickstart.md`

**Tests**: TDD required — one regression test per problem failing before the fix and passing after.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Regression Tests First (Red Phase)

- [X] T001 [US1] Add regression tests for strict `dig` reply parsing (`SERVFAIL`, `REFUSED`, empty `ANSWER: 0`, and valid `NOERROR` with answer) in `linux/tests/test_dns.sh`
- [X] T002 [US2] Add regression tests for cross-manager `dns set` and `dns on` leaving at most 1 active override in `linux/tests/test_dns.sh`
- [X] T003 [US3] Add regression tests for live `systemd-resolved` drift detection (live link differs from saved) and unreadable live servers (never echoing saved values as live) in `linux/tests/test_dns.sh`
- [X] T004 [US4] Add regression tests for `dns uninstall` restoring exact saved `systemd-resolved` link settings (`PREV_DNS`, `PREV_DOMAINS`, `PREV_DEFAULT_ROUTE`) and failing honestly when `PREV_CAPTURED=0` in `linux/tests/test_dns.sh`
- [X] T005 Run `bash linux/tests/test_dns.sh` and confirm all 4 new regression test groups fail before implementing fixes

## Phase 2: Implementation (Green Phase)

- [X] T006 [US1] Implement `dig_server_ok()` using `dig +time="$LOOKUP_TIMEOUT" +tries=1 +nocmd +noall +comments +answer` requiring exit `0`, `status: NOERROR`, not `ANSWER: 0`, and ≥1 answer record line in `linux/bin/dns`
- [X] T007 [US2] Add `clear_other_active_backends()` and use `list_active_backends()` in `cmd_set` and `cmd_on` (plus `cmd_off`, `cmd_status`, `run_uninstall`) in `linux/bin/dns` so at most 1 override is active after `on`/`set`
- [X] T008 [US3] Update `cmd_status()` in `linux/bin/dns` to read live DNS servers of the affected `systemd-resolved` link (`resolvectl dns "$iface"`), warn on drift, and report `unreadable` instead of substituting saved values when unreadable
- [X] T009 [US4] Update `resolved_restore_link_state()` to use `shared_run_priv` and call it from `run_uninstall()` in `linux/bin/dns` so `off` and `uninstall` share the exact same restore logic

## Phase 3: Verification

- [X] T010 Update baseline mock `dig` in `linux/tests/test_dns.sh` to emit realistic `NOERROR` + answer output, run `bash -n linux/bin/dns linux/tests/test_dns.sh`, and run `bash linux/tests/test_dns.sh` confirming 0 failures
