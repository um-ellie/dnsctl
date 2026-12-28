# Tasks: Named Profiles, Drift Detection, Version Flag & Bash Completion

**Input**: Design documents from `specs/018-profiles-drift-completion/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contracts.md`, `quickstart.md`

**Tests**: Explicitly requested for valid/invalid profile names, mistyped IPs, config migration, drift warnings, `--version`, and completion install/uninstall.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (`[US1]`, `[US2]`, `[US3]`, `[US4]`)
- Include exact file paths in descriptions

## Phase 1: User Story 1 - Named DNS Profiles (Priority: P1) 🎯 MVP

- [X] T001 [US1] Implement `is_valid_profile_name()`, `PROFILE_<name>` parsing/serialization in `read_conf()` / `write_conf_state()`, `dns set <name> <ip|preset>...` (rejecting mistyped IPs & preset clashes with exit `4`), `dns on <name>`, and `dns profiles [list|rm <name>]` in `linux/bin/dns` while keeping existing `SERVERS="..."` configs working without data loss

## Phase 2: User Story 2 - Read-Only Drift Detection (Priority: P2)

- [X] T002 [US2] Add set-based read-only drift detection in `cmd_status()` in `linux/bin/dns` comparing expected override servers against actual non-stub servers and emitting `[WARN] DNS drift detected! Expected: ... | Actual: ...` when they differ

## Phase 3: User Story 3 - `--version` Flag (Priority: P2)

- [X] T003 [US3] Add `DNS_VERSION="v1.0.0"` and handle `--version` / `-V` in `linux/bin/dns`

## Phase 4: User Story 4 - User-Local Bash Tab Completion (Priority: P3)

- [X] T004 [US4] Add `print_completion_bash()` (`dns completion bash`), completion file removal in `run_uninstall()`, and updated help text in `linux/bin/dns`
- [X] T005 [P] [US4] Update `linux/install.sh` to install the Bash completion file to `${DNS_COMPLETION_FILE:-${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion/completions/dns}` without editing shell startup files

## Phase 5: Tests & Documentation

- [X] T006 Add tests in `linux/tests/test_dns.sh` for valid/invalid profile names, preset clashes, mistyped IP rejection, config migration without data loss, `dns on <name>`, `dns profiles [list|rm]`, drift warnings (and no false warning on reorder), `--version`, and completion install/uninstall
- [X] T007 [P] Update `README.md` with profiles, drift warning, `--version`, and Bash completion
- [X] T008 [P] Update `README.fa.md` to match `README.md`
- [X] T009 [P] Update `docs/linux.md` to document profiles, drift detection, `--version`, and completion path
- [X] T010 [P] Update `docs/linux.fa.md` to match `docs/linux.md`

## Phase 6: Verification

- [X] T011 Run `bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh` and `bash linux/tests/test_dns.sh` and confirm 0 failures
