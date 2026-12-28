# Tasks: Ephemeral NetworkManager Overrides & Reliable `systemd-resolved` Mode

**Input**: Design documents from `specs/017-ephemeral-nm-resolved/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contracts.md`, `quickstart.md`

**Tests**: Mock-based tests covering every requirement (including `/etc` migration) are explicitly required by the feature specification.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (`[US1]`, `[US2]`, `[US3]`)
- Include exact file paths in descriptions

## Phase 1: User Story 1 - Ephemeral NetworkManager Override & Safe `/etc` Migration (Priority: P1) 🎯 MVP

**Goal**: Write NetworkManager overrides under `/run/NetworkManager/conf.d`, safely detect and remove only tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` files on `on`/`off`/`uninstall`, never touch unmanaged files or symlinks, and report non-persistence across reboot in `dns status`.

- [X] T001 [US1] Move `NM_DIR`/`NM_DROPIN` to `${ROOT}/run/NetworkManager/conf.d` in `linux/bin/dns`, add `OLD_NM_DROPIN`, `NM_MARKER`, `is_managed_nm_dropin()`, and `cleanup_old_etc_nm_dropin()` across `_backend_nm apply`, `cmd_off`, `run_uninstall`, and `list_active_backends()`, and note reboot ephemerality in `cmd_status` when NetworkManager is active

## Phase 2: User Story 2 - Reliable `systemd-resolved` Routing, Real Upstream Status & Exact Rollback (Priority: P1)

**Goal**: Route all queries to chosen servers (`~.`), show real upstream DNS servers instead of `127.0.0.53`, and snapshot/restore exact prior link settings on `off` and rollback (reporting honestly with a recovery command if restoration cannot be guaranteed).

- [X] T002 [US2] Add `resolved_capture_link_state()`, `resolved_restore_link_state()`, and `filter_stub_servers()` helpers in `linux/bin/dns`; update `_backend_resolved` to apply `dns`, `domain ~.`, and `default-route yes` while preserving original `PREV_*` snapshot across active updates; restore prior link state on `off`/rollback (failing honestly with recovery command if unguaranteed); update `cmd_status` to filter `127.0.0.53`/`127.0.0.54` and report real upstream servers

## Phase 3: Mock-Based Tests for US1 & US2

**Goal**: Verify every requirement with isolated mock-root tests (never touching host DNS).

- [X] T003 [US1] Update existing NetworkManager path assertions and add tests for `/run/NetworkManager/conf.d/99-dns.conf`, safe migration of tool-managed `/etc` file on `on`/`off`/`uninstall`, preservation + warning of unmanaged `/etc` files & symlinks, and `dns status` reboot note in `linux/tests/test_dns.sh`
- [X] T004 [US2] Update `resolvectl` mock and add tests for `domain ~.` + `default-route yes`, stub `127.0.0.53` filtering in `dns status`, exact prior link restoration on `off`/rollback, and honest failure + recovery command when prior state is not captured or restore fails in `linux/tests/test_dns.sh`

## Phase 4: User Story 3 - Home-Only Layout, Security Trade-Off Docs & Real-System Checklist (Priority: P2)

**Goal**: Document Home+`sudo` security trade-off, ephemeral `/run` NetworkManager behavior, `systemd-resolved` routing/restoration, and add a concise manual test checklist for real systems including reboot behavior.

- [X] T005 [P] [US3] Update `README.md` with Home+`sudo` security trade-off, ephemeral `/run/NetworkManager/conf.d` note, and `systemd-resolved` summary
- [X] T006 [P] [US3] Update `README.fa.md` to match `README.md`
- [X] T007 [P] [US3] Update `docs/linux.md` with ephemeral `/run` NetworkManager path, migration rules, `systemd-resolved` routing/snapshot/restore details, Home+`sudo` security trade-off, and a short manual test checklist for real `systemd-resolved` and `NetworkManager` systems (including reboot behavior)
- [X] T008 [P] [US3] Update `docs/linux.fa.md` to match `docs/linux.md`

## Phase 5: Verification

- [X] T009 Run `bash -n linux/bin/dns linux/tests/test_dns.sh` and `bash linux/tests/test_dns.sh` and confirm 0 failures

## Dependencies & Execution Order

- **T001 → T002**: Sequential edits in `linux/bin/dns`.
- **T003, T004**: After T001–T002 (sequential in `linux/tests/test_dns.sh`).
- **T005–T008**: All 4 docs files can run in parallel.
- **T009**: Runs last to validate everything green.
