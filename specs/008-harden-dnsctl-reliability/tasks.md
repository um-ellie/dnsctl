---

description: "Task list for Harden dnsctl Reliability and Status UX"
---

# Tasks: Harden dnsctl Reliability and Status UX

**Input**: Design documents from `/specs/008-harden-dnsctl-reliability/`  
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/cli-contract.md, quickstart.md

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3)
- Include exact file paths in descriptions

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Verify baseline test suite before making changes

- [X] T001 Run existing Linux test suite to establish passing baseline in `linux/tests/test_dnsctl.sh`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared internal helpers that simplify Linux backend operations used by US1 and US2

- [X] T002 Remove `_CACHED_RC_SET` and `_CACHED_RC_OUT` global cache variables and `read_resolvconf_cached` in `linux/bin/dnsctl`
- [X] T003 Extract a shared `read_kv` helper to replace the three duplicated `while IFS= read -r` key-value parsing loops (`backend_active_servers`, `backend_apply`, `backend_remove`) in `linux/bin/dnsctl`

**Checkpoint**: Linux backend helpers are clean and all 88 baseline tests still pass.

---

## Phase 3: User Story 1 - Safe Rollback and Adapter Tracking During DNS Updates (Priority: P1) 🎯 MVP

**Goal**: Ensure partial failures during `dns-set` (Windows) and `systemd-resolved` activation (Linux) roll back cleanly, and handle active default-route adapter changes on Windows.

**Independent Test**: Simulate a `config.json` write failure during `Cmd-Set` while active and a `RESOLVED_STATE` write failure during `systemd-resolved` activation; verify adapter/interface DNS and state files are fully reverted. Simulate switching default-route adapter while active on Windows and verify the old adapter is restored before applying to the new one.

### Tests for User Story 1

- [X] T004 [P] [US1] Add test for `systemd-resolved` rollback when `RESOLVED_STATE` write fails after `resolvectl dns` in `linux/tests/test_dnsctl.sh`
- [X] T005 [P] [US1] Add test coverage or verification script for Windows `Cmd-Set` config-write rollback and adapter-change restoration in `windows/tests/test_dnsctl.ps1`

### Implementation for User Story 1

- [X] T006 [US1] Ensure `systemd-resolved` rollback reverts the target interface via `resolvectl revert` even when `RESOLVED_STATE` (`data-model.md` Active State `INTERFACE` / `SERVERS`) was not yet written in `linux/bin/dnsctl`
- [X] T007 [US1] Update `Invoke-ApplyAndVerify` in `windows/bin/dnsctl.ps1` to return a rollback handle and restore `prevState.interface_index` (`data-model.md` Adapter Transition State `interface_index`, `prior_ipv4`, `prior_ipv6`) when the active default-route adapter changes while `state.json` is active
- [X] T008 [US1] Update `Cmd-Set` in `windows/bin/dnsctl.ps1` to invoke the rollback handle from `Invoke-ApplyAndVerify` if `Write-JsonAtomic -Path $ConfigFile` (`data-model.md` Saved DNS Configuration) fails

**Checkpoint**: User Story 1 rollback and adapter-switching behaviors are independently testable and verified.

---

## Phase 4: User Story 2 - Fast Status Checks and Saved DNS Visibility (Priority: P2)

**Goal**: Make Windows `dns-status` perform a single DNS lookup attempt without retry delays, surface `Saved` servers in `dns-status` while keeping `dns-set` (save-only when off) and `dns-on` (activate) strictly separated, and simplify IP validation.

**Independent Test**: Verify `Cmd-Status` invokes `Test-DnsLookup -Attempts 1`, `dns-status` outputs `Saved      : <servers|none>` per `contracts/cli-contract.md`, `dns-set` while off never activates DNS, and strict IPv4/IPv6 validation passes all edge cases.

### Tests for User Story 2

- [X] T009 [P] [US2] Add Linux tests for `Saved      :` line in `dns-status` (both when configured and `none`), `dns-set` save-only behavior when `off`, and `is_valid_ipv6` edge cases in `linux/tests/test_dnsctl.sh`
- [X] T010 [P] [US2] Add Windows tests for single-attempt `Test-DnsLookup -Attempts 1` in `Cmd-Status`, `Saved      :` output, and `Test-ValidIPv4`/`Test-ValidIPv6` strict validation in `windows/tests/test_dnsctl.ps1`

### Implementation for User Story 2

- [X] T011 [P] [US2] Update `cmd_status` to read config and print `Saved      : <servers|none>` per `contracts/cli-contract.md` in `linux/bin/dnsctl`
- [X] T012 [P] [US2] Tidy `is_valid_ipv6` while preserving all strict IPv6 validation rules (`data-model.md` Saved DNS Configuration) in `linux/bin/dnsctl`
- [X] T013 [US2] Add `[int]$Attempts = 3` parameter to `Test-DnsLookup`, call `Test-DnsLookup -Attempts 1` in `Cmd-Status`, and print `Saved      : <servers|none>` per `contracts/cli-contract.md` in `windows/bin/dnsctl.ps1`
- [X] T014 [US2] Simplify `Test-ValidIPv4` and `Test-ValidIPv6` around `[System.Net.IPAddress]::TryParse` while preserving the strict no-leading-zero IPv4 octet check (`data-model.md` Saved DNS Configuration) in `windows/bin/dnsctl.ps1`

**Checkpoint**: `dns-status` is fast and shows saved DNS on both platforms; `dns-set` and `dns-on` roles remain strictly separated.

---

## Phase 5: User Story 3 - Hardened Installers, Uninstallers, and Windows Elevation (Priority: P3)

**Goal**: Harden Windows wrapper generation, Linux NetworkManager drop-in cleanup on uninstall, and Windows UAC elevation quote/exit-code handling.

**Independent Test**: Run `linux/uninstall.sh` when `dns-off` fails and verify `99-dnsctl.conf` is removed; verify `windows/install.ps1` generates valid `.cmd` wrappers directly; verify `Invoke-Elevated` handles single quotes in paths and non-integer/missing exit codes.

### Tests for User Story 3

- [X] T015 [P] [US3] Add test for `linux/uninstall.sh` removing `etc/NetworkManager/conf.d/99-dnsctl.conf` when `dns-off` fails in `linux/tests/test_dnsctl.sh`

### Implementation for User Story 3

- [X] T016 [P] [US3] Clean up `${ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf` via `remove_privileged_file` even when `dns-off` fails or is non-executable in `linux/uninstall.sh`
- [X] T017 [P] [US3] Replace regex replacement of `dnsctl.cmd` with direct `.cmd` wrapper content generation for `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, and `dns-status.cmd` in `windows/install.ps1`
- [X] T018 [P] [US3] Escape single quotes in `$outFile`, `$errFile`, `$codeFile` and use `[int]::TryParse` for exit code parsing in `Invoke-Elevated` in `windows/bin/dnsctl.ps1`

**Checkpoint**: All installer, uninstaller, and elevation hardening items are complete.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Full verification across the repository

- [X] T019 Run full Linux test suite `bash linux/tests/test_dnsctl.sh` and verify all tests pass
- [ ] T020 Validate Windows PowerShell syntax and quickstart checks from `specs/008-harden-dnsctl-reliability/quickstart.md` (requires Windows/PowerShell; `pwsh` not installed in current Linux environment)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies — run first.
- **Foundational (Phase 2)**: Depends on Phase 1 — simplifies `linux/bin/dnsctl` before US1/US2 edits.
- **User Stories (Phase 3–5)**: Depend on Phase 2; US1, US2, US3 can proceed in priority order (P1 → P2 → P3) or in parallel across Linux/Windows files.
- **Polish (Phase 6)**: Depends on Phases 3–5.

### Parallel Opportunities

- Within US1: `T004` and `T005` (test files) can run in parallel; `T006` (Linux) and `T007`–`T008` (Windows) touch separate files and can run in parallel.
- Within US2: `T009` and `T010` can run in parallel; `T011`–`T012` (Linux) and `T013`–`T014` (Windows) can run in parallel.
- Within US3: `T015`, `T016`, `T017`, `T018` all target independent files (`test_dnsctl.sh`, `uninstall.sh`, `install.ps1`, `dnsctl.ps1`).

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 (T001) and Phase 2 (T002–T003).
2. Complete Phase 3 (T004–T008) for rollback and adapter-switching safety.
3. Validate US1 independently before moving to US2 and US3.
