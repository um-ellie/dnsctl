# Tasks: dnsctl System DNS Switcher

**Input**: Design documents from `/specs/001-dnsctl-switcher/`
**Prerequisites**: plan.md (required), spec.md (required for user stories), research.md, data-model.md, contracts/cli-contract.md, quickstart.md

**Tests**: Included as requested in the implementation plan (`tests/test_dnsctl.sh` running backend and CLI flows against a mock `DNSCTL_ROOT` directory without touching the host system).

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3, US4, US5)
- Include exact file paths in descriptions

## Path Conventions

- Main CLI script: `bin/dnsctl`
- Systemd unit for reboot persistence/cleanup: `systemd/dnsctl.service`
- Install / uninstall scripts: `install.sh`, `uninstall.sh`
- Plain Bash test suite: `tests/test_dnsctl.sh`

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Initialize repository directories and skeleton executables

- [x] T001 Create repository directory layout (`bin/`, `systemd/`, `tests/`) and empty executable `bin/dnsctl`
- [x] T002 [P] Initialize plain Bash test harness with `DNSCTL_ROOT` mock directory and mock `PATH` shim helpers in `tests/test_dnsctl.sh`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core config parsing, IP validation, backend detection/abstraction, and command dispatch required by all user stories

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [x] T003 Implement safe line-by-line `KEY=VALUE` config reader and atomic temp-file writer for `Persistent Configuration.SERVERS`, `Persistent Configuration.PERSIST`, and `Persistent Configuration.PRESET_<name>` (per `data-model.md`) in `bin/dnsctl`
- [x] T004 Implement pure-Bash IPv4 and IPv6 literal validators (rejecting hostnames, ports, CIDR masks, and malformed octets/hextets per `data-model.md` `Persistent Configuration.SERVERS`) in `bin/dnsctl`
- [x] T005 Implement backend detection (`openresolv` excluding `systemd-resolved` shim first, `NetworkManager` second) and the three-function backend interface (`backend_apply`, `backend_remove`, `backend_status`) for `Runtime / Backend State.Override Active`, `Runtime / Backend State.Override Target`, and `Runtime / Backend State.Active System DNS` (per `data-model.md`) in `bin/dnsctl`
- [x] T006 Implement `basename "$0"` symlink and subcommand router (`dns-on`/`on`, `dns-off`/`off`, `dns-set`/`set`, `dns-status`/`status`, `boot-sync`) and exit code constants (`0`, `1`, `2`) in `bin/dnsctl`
- [x] T007 [P] Add foundational unit tests for config parsing/writing, IPv4/IPv6 validation, and `openresolv`/`NetworkManager` backend detection and `backend_apply`/`backend_remove`/`backend_status` against mock shims in `tests/test_dnsctl.sh`

**Checkpoint**: Foundation ready — user story implementation can now begin

---

## Phase 3: User Story 1 - Toggle Custom System DNS On and Off (Priority: P1) 🎯 MVP

**Goal**: Enable toggling custom system-wide DNS on (`dns-on`) and cleanly back off (`dns-off`) with bounded lookup verification, automatic rollback on failure, idempotency, and optional `--persist` flag

**Independent Test**: Run mock-root tests verifying `dns-on` applies `SERVERS`, passes `getent hosts example.com`, `dns-off` restores original state idempotently, failed lookup triggers rollback, and `--persist` toggles `PERSIST`

### Implementation for User Story 1

- [x] T008 [US1] Implement post-change verification (`timeout 2 getent hosts example.com`) and in-memory `Runtime / Backend State.Rollback Snapshot` restoration (per `data-model.md`) in `bin/dnsctl`
- [x] T009 [US1] Implement `cmd_on` supporting `-p`/`--persist` updating `Persistent Configuration.PERSIST` (per `data-model.md`), empty `SERVERS` guard, idempotency, backend invocation, verification, and rollback in `bin/dnsctl`
- [x] T010 [US1] Implement `cmd_off` (idempotent removal via `backend_remove`, resetting `Persistent Configuration.PERSIST` to `no` per `data-model.md`) and `cmd_boot_sync` in `bin/dnsctl`
- [x] T011 [P] [US1] Add integration tests for `dns-on`, `dns-off`, idempotent repeats, `--persist`, and lookup-failure automatic rollback for both `openresolv` and `NetworkManager` mocks in `tests/test_dnsctl.sh`

**Checkpoint**: At this point, User Story 1 (`dns-on` / `dns-off` MVP) is fully functional and testable independently

---

## Phase 4: User Story 2 - Configure DNS Servers and Named Presets (Priority: P1)

**Goal**: Configure custom IPv4/IPv6 DNS servers and use/manage built-in (`cloudflare`, `google`, `quad9`) and custom named presets via `dns-set`, with immediate application and rollback when DNS is active

**Independent Test**: Run mock-root tests verifying `dns-set` validates IPv4/IPv6 inputs, resolves built-in and saved custom presets, persists changes to mock `dnsctl.conf`, and immediately re-applies (or rolls back) when custom DNS is active

### Implementation for User Story 2

- [x] T012 [US2] Define read-only `Built-in Presets.cloudflare`, `Built-in Presets.google`, and `Built-in Presets.quad9` mappings and preset lookup helper (per `data-model.md`) in `bin/dnsctl`
- [x] T013 [US2] Implement `cmd_set` positional server/preset resolution, IP validation, atomic persistence of `Persistent Configuration.SERVERS`, and immediate apply + `Runtime / Backend State.Rollback Snapshot` rollback when active (per `data-model.md`) in `bin/dnsctl`
- [x] T014 [US2] Implement `dns-set --save <name> <server>...`, `--delete <name>`, and `--list` enforcing `Persistent Configuration.PRESET_<name>` naming and non-collision constraints (per `data-model.md`) in `bin/dnsctl`
- [x] T015 [P] [US2] Add integration tests for `dns-set` IPv4/IPv6 validation, invalid input rejection, built-in presets, custom preset `--save`/`--delete`/`--list`, and active-mode rollback in `tests/test_dnsctl.sh`

**Checkpoint**: At this point, User Stories 1 and 2 work together cleanly and independently

---

## Phase 5: User Story 3 - Inspect DNS and System Manager Status (Priority: P2)

**Goal**: Provide a fast, compact 4-line `dns-status` overview showing custom DNS state, active servers, detected DNS manager, and test lookup result

**Independent Test**: Run mock-root tests verifying `dns-status` prints exact 4-line status for on/off, openresolv/NetworkManager, and lookup ok/failed without requiring root privileges

### Implementation for User Story 3

- [x] T016 [US3] Implement helper to read `Runtime / Backend State.Active System DNS` (`nameserver` entries from `$DNSCTL_ROOT/etc/resolv.conf` per `data-model.md`) and run non-mutating test lookup in `bin/dnsctl`
- [x] T017 [US3] Implement `cmd_status` printing the 4-line summary (`Custom DNS`, `Servers`, `Manager`, `Lookup`) per `contracts/cli-contract.md` in `bin/dnsctl`
- [x] T018 [P] [US3] Add integration tests for `dns-status` output formatting across on/off states, both backends, and lookup pass/fail in `tests/test_dnsctl.sh`

**Checkpoint**: `dns-status` accurately reports system, backend, and lookup state in 4 lines

---

## Phase 6: User Story 4 - Single-Command Install, Uninstall, Elevation, and Help (Priority: P3)

**Goal**: Support automatic privilege elevation when non-root, clear `--help` on every command, and single-command `install.sh` / `uninstall.sh` with clean systemd boot-sync support

**Independent Test**: Verify `--help` exits `0` without elevation on all commands, non-root invocation triggers mock elevation helper, and `install.sh` / `uninstall.sh` work cleanly against a temporary `DESTDIR`/`PREFIX` or mock root

### Implementation for User Story 4

- [x] T019 [US4] Implement per-command `--help`/`-h` usage text (`dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`) per `contracts/cli-contract.md` prior to privilege checks in `bin/dnsctl`
- [x] T020 [US4] Implement automatic root elevation (`sudo -- "$0" "$@"`, with `pkexec` fallback) for mutating commands (`on`, `off`, `set`) when `id -u != 0` and `DNSCTL_ROOT` is unset in `bin/dnsctl`
- [x] T021 [P] [US4] Create `systemd/dnsctl.service` oneshot unit invoking `/usr/local/bin/dnsctl boot-sync` after network/NetworkManager startup
- [x] T022 [US4] Create `install.sh` installing `bin/dnsctl` to `/usr/local/bin/dnsctl`, symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`), default `/etc/dnsctl.conf`, and `systemd/dnsctl.service` (supporting `PREFIX`/`ROOT` overrides for safe verification)
- [x] T023 [US4] Create `uninstall.sh` running `dns-off` if active and removing `/usr/local/bin/dnsctl`, symlinks, `/etc/dnsctl.conf`, and `dnsctl.service`
- [x] T024 [P] [US4] Add tests for `--help` outputs, non-root auto-elevation shim, and `install.sh` / `uninstall.sh` file lifecycle in `tests/test_dnsctl.sh`

**Checkpoint**: All four user stories are complete and independently testable

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Final line-budget verification, documentation, syntax/lint checks, and end-to-end test validation

- [x] T025 [P] Add concise `README.md` covering installation, commands, presets, generic network hook note, and uninstallation in `README.md`
- [x] T026 Audit `bin/dnsctl` line count (keep roughly under 300 lines), English-only comments/messages, and POSIX-friendly Bash practices (`bash -n` on all scripts; `shellcheck` if installed)
- [x] T027 Run full `bash tests/test_dnsctl.sh` suite and validate all scenarios against `specs/001-dnsctl-switcher/quickstart.md`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies — starts immediately.
- **Foundational (Phase 2)**: Depends on Setup — BLOCKS all user stories (`T003`–`T006` sequentially on `bin/dnsctl`; `T007` in parallel once interfaces are defined).
- **User Story 1 (Phase 3 - P1)**: Depends on Foundational completion (`T008` → `T009` → `T010`; `T011` alongside/after `T010`).
- **User Story 2 (Phase 4 - P1)**: Depends on Foundational completion; integrates with `backend_apply`/`verify` from US1 (`T012` → `T013` → `T014`; `T015` after `T014`).
- **User Story 3 (Phase 5 - P2)**: Depends on Foundational completion (`T016` → `T017`; `T018` after `T017`).
- **User Story 4 (Phase 6 - P3)**: `T019`–`T020` modify `bin/dnsctl`; `T021` (`systemd/dnsctl.service`), `T022` (`install.sh`), `T023` (`uninstall.sh`), and `T024` (`tests/test_dnsctl.sh`) follow cleanly.
- **Polish (Phase 7)**: Depends on all prior phases complete.

### Parallel Opportunities

- `T001` and `T002` in Phase 1 touch different files and can run in parallel.
- Test tasks (`T007`, `T011`, `T015`, `T018`, `T024`) modify `tests/test_dnsctl.sh` and can run in parallel with unrelated `bin/dnsctl` or `systemd/`/`README.md` edits.
- In Phase 6, `T021` (`systemd/dnsctl.service`) can be authored in parallel with `T019`/`T020` (`bin/dnsctl`).
- In Phase 7, `T025` (`README.md`) can be written in parallel with `T026` code audit.

### Parallel Example: Phase 6

```bash
# Author systemd unit while adding --help and elevation to bin/dnsctl:
Task: "T019/T020 Add --help and privilege elevation in bin/dnsctl"
Task: "T021 [P] Create systemd/dnsctl.service"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 (Setup) and Phase 2 (Foundational).
2. Complete Phase 3 (User Story 1: `dns-on`, `dns-off`, verification + rollback).
3. **STOP and VALIDATE**: Run mock tests (`T011`) to confirm core on/off switching and rollback work end-to-end.

### Incremental Delivery

1. Setup + Foundational → Core config, IP validation, and `openresolv`/`NetworkManager` backends ready.
2. Add US1 (`dns-on`/`dns-off`) → Test independently (MVP).
3. Add US2 (`dns-set` + built-in/custom presets) → Test independently.
4. Add US3 (`dns-status`) → Test independently.
5. Add US4 (`--help`, auto-elevation, `install.sh`, `uninstall.sh`, `dnsctl.service`) → Test independently.
6. Polish (`README.md`, line-count & syntax audit, full test pass).

---

## Notes

- Because `bin/dnsctl` is intentionally a single ~300-line script, tasks touching `bin/dnsctl` are ordered sequentially (`T003`–`T006`, `T008`–`T010`, `T012`–`T014`, `T016`–`T017`, `T019`–`T020`) to avoid merge conflicts, while separate files (`tests/test_dnsctl.sh`, `systemd/dnsctl.service`, `README.md`) are parallelized with `[P]`.
- Every constrained field in `data-model.md` (`Persistent Configuration.SERVERS`, `PERSIST`, `PRESET_<name>`, `Built-in Presets.*`, `Runtime / Backend State.*`) is explicitly mapped and cited in implementing tasks.
