---

description: "Task list for Cross-Platform dnsctl (Linux & Windows 11)"
---

# Tasks: Cross-Platform `dnsctl` (Linux & Windows 11)

**Input**: Design documents from `specs/003-cross-platform-dnsctl/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (`US1`, `US2`, `US3`, `US4`)
- Exact file paths are included in every task description.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Establish cleanly separated `linux/` and `windows/` directory structures per `plan.md`.

- [X] T001 Create separated platform directory tree `linux/bin/`, `linux/tests/`, `windows/bin/`, `windows/wrappers/`, and `windows/tests/`

---

## Phase 2: Foundational (Linux Separation & Regression Baseline)

**Purpose**: Move existing Linux implementation into `linux/` cleanly so Linux and Windows 11 are completely decoupled before new feature work begins.

**⚠️ CRITICAL**: Existing Linux functionality and all 76 tests must pass in the new `linux/` layout before proceeding.

- [X] T002 Move Linux core script from `bin/dnsctl` to `linux/bin/dnsctl`
- [X] T003 [P] Move Linux installer and uninstaller from `install.sh` and `uninstall.sh` to `linux/install.sh` and `linux/uninstall.sh` (updating `SRC_DIR` reference to `linux/bin/dnsctl`)
- [X] T004 [P] Move Linux test suite from `tests/test_dnsctl.sh` to `linux/tests/test_dnsctl.sh` and update script/installer paths to `linux/`
- [X] T005 Run `bash linux/tests/test_dnsctl.sh` and verify all 76 existing Linux tests pass with 0 failures

**Checkpoint**: Linux implementation is cleanly isolated under `linux/` and verified green.

---

## Phase 3: User Story 1 - Unified OS-Detecting Installation & Clean Removal (Priority: P1) 🎯 MVP

**Goal**: Provide a single `curl`-based polyglot `/install` entry point that detects Linux vs Windows 11 and dispatches to the matching platform installer, plus clean Windows 11 install/uninstall and `.cmd` wrappers.

**Independent Test**: Run `DNSCTL_ROOT="$(mktemp -d)" bash linux/install.sh` on Linux; test `/install` OS-detection logic on Linux and Windows 11; verify `windows/install.ps1` and `windows/uninstall.ps1` install/remove wrappers and User `PATH` cleanly.

### Implementation for User Story 1

- [X] T006 [P] [US1] Create `.cmd` CLI wrappers (`dnsctl.cmd`, `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, `dns-status.cmd`) in `windows/wrappers/` per `contracts/cli-contract.md`
- [X] T007 [P] [US1] Implement Windows 11 installer in `windows/install.ps1` (install `dnsctl.ps1`, `wrappers/*.cmd`, and `uninstall.ps1` to `%LocalAppData%\dnsctl`, add `%LocalAppData%\dnsctl\bin` to User `PATH`, initialize `%ProgramData%\dnsctl\config.json` per `contracts/installer-contract.md`)
- [X] T008 [P] [US1] Implement Windows 11 uninstaller in `windows/uninstall.ps1` (run `dns-off` first to restore prior DNS, remove `%LocalAppData%\dnsctl`, clean User `PATH`, remove `%ProgramData%\dnsctl` per `contracts/installer-contract.md`)
- [X] T009 [US1] Create unified polyglot OS-detecting `curl` installer in `install` at repository root (handles `bash`/`sh` on Linux and Git Bash via `uname -s`, and `cmd.exe`/PowerShell on Windows 11, failing cleanly on unsupported OSes per `contracts/installer-contract.md`)

**Checkpoint**: Both Linux and Windows 11 can be installed from the single `/install` entry point and cleanly uninstalled.

---

## Phase 4: User Story 2 - Consistent, Simple DNS Switching on Linux and Windows 11 (Priority: P1)

**Goal**: Implement core DNS switching (`dns-set`, `dns-on`, `dns-off`), IPv4/IPv6 validation, presets, exact prior DNS snapshotting (DHCP vs Static), lookup verification, and automatic rollback in `windows/bin/dnsctl.ps1` with full parity to `linux/bin/dnsctl`.

**Independent Test**: Exercise `dns-set`, `dns-on`, and `dns-off` on Windows 11 (or via mocked `NetTCPIP`/`DnsClient` cmdlets) for presets (`cloudflare`, `google`, `quad9`), custom IPv4/IPv6, DHCP-to-static restore, and lookup-failure rollback.

### Implementation for User Story 2

- [X] T010 [US2] Scaffold `windows/bin/dnsctl.ps1` with unified exit codes (`0`–`10` per `contracts/cli-contract.md`), built-in presets (`cloudflare`, `google`, `quad9` per `data-model.md` Built-in Presets), and strict IPv4/IPv6 validation
- [X] T011 [US2] Implement config management in `windows/bin/dnsctl.ps1` for `%ProgramData%\dnsctl\config.json` (`data-model.md` Saved DNS Configuration: `servers` array with safe fallback to `cloudflare` on missing/corrupt files)
- [X] T012 [US2] Implement active default-route adapter discovery (`Get-NetRoute` / `Get-NetIPConfiguration`) and exact prior DNS snapshot persistence in `windows/bin/dnsctl.ps1` for `%ProgramData%\dnsctl\state.json` (`data-model.md` Prior DNS Snapshot: `active`, `interface_index`, `interface_alias`, `applied_servers`, `prior_ipv4`, `prior_ipv6`)
- [X] T013 [US2] Implement `Set-DnsClientServerAddress` apply/restore (`-ResetServerAddresses` for `dhcp` mode, `-ServerAddresses` for `static` mode), `Clear-DnsClientCache` + retryable `Resolve-DnsName` verification, and automatic rollback in `windows/bin/dnsctl.ps1`
- [X] T014 [US2] Wire `cmd_on`, `cmd_off`, and `cmd_set` commands in `windows/bin/dnsctl.ps1` matching `contracts/cli-contract.md` behavior and output messages

**Checkpoint**: Core DNS switching, validation, presets, lookup verification, and exact DHCP/Static rollback work identically across Linux and Windows 11.

---

## Phase 5: User Story 3 - Non-Elevated Status & Safe Privilege/Concurrency Handling (Priority: P2)

**Goal**: Ensure `dns-status` runs without Administrator/root privileges and prints the standard 4-line summary, mutating commands elevate cleanly via UAC with output/exit-code relay, single-instance `Mutex` locking prevents concurrent mutations, and `-h`/`--help` works on all commands.

**Independent Test**: Run `dns-status` and `--help` as a standard unprivileged Windows 11 user; verify mutating commands acquire `Global\dnsctl.lock` and trigger UAC elevation when non-admin.

### Implementation for User Story 3

- [X] T015 [US3] Implement non-elevated `cmd_status` in `windows/bin/dnsctl.ps1` printing the exact 4-line format (`Custom DNS`, `Servers`, `Manager`, `Lookup` per `contracts/cli-contract.md`)
- [X] T016 [US3] Implement UAC self-elevation (`Start-Process powershell.exe -Verb RunAs -Wait` with temp log relay for stdout/stderr and exit code) for `on`, `off`, and `set` in `windows/bin/dnsctl.ps1`
- [X] T017 [US3] Implement named `System.Threading.Mutex` (`Global\dnsctl.lock`) single-instance concurrency lock and `-h`/`--help` handler in `windows/bin/dnsctl.ps1`

**Checkpoint**: `dns-status` works unprivileged; mutating commands are lock-protected and elevate cleanly.

---

## Phase 6: User Story 4 - Cleanly Separated Platform Architecture & Isolated Testing (Priority: P2)

**Goal**: Provide an isolated Windows 11 test suite that mocks `NetTCPIP`/`DnsClient` cmdlets and verifies all safety scenarios without modifying real host network adapters, and confirm zero cross-contamination with Linux.

**Independent Test**: Run `windows/tests/test_dnsctl.ps1` and `bash linux/tests/test_dnsctl.sh` independently; verify 100% pass rate and zero host DNS changes.

### Implementation for User Story 4

- [X] T018 [P] [US4] Create isolated Windows 11 test suite in `windows/tests/test_dnsctl.ps1` covering IPv4/IPv6 validation, presets, missing/corrupt config fallback, DHCP/Static snapshot & restore, lookup-failure rollback, `dns-status` 4-line output, help flags, and lock contention using mocked cmdlets and temporary directories
- [X] T019 [US4] Verify `linux/` and `windows/` contain zero cross-platform runtime dependencies and run `bash linux/tests/test_dnsctl.sh` to confirm zero regressions

**Checkpoint**: Both platforms have independent, isolated test suites with zero host side effects.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Update bilingual documentation and run end-to-end quickstart checks.

- [X] T020 [P] Update `README.md` (English & فارسی) with the single `curl` install command for Linux and Windows 11, uninstall instructions, and updated `linux/` & `windows/` test commands
- [X] T021 Run `quickstart.md` validation checks (Linux `linux/tests/test_dnsctl.sh`, `DNSCTL_ROOT` mock install/uninstall, and `/install` syntax/lint checks)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: Starts immediately.
- **Phase 2 (Foundational)**: Depends on Phase 1; blocks all user stories until Linux baseline is verified in `linux/`.
- **Phase 3 (US1 - Installer & Wrappers)**: Depends on Phase 2.
- **Phase 4 (US2 - Windows Core DNS Switching)**: Depends on Phase 2 (can run in parallel with US1 after Phase 2).
- **Phase 5 (US3 - Status, Elevation, Locking)**: Depends on Phase 4 (`windows/bin/dnsctl.ps1` scaffold).
- **Phase 6 (US4 - Isolated Testing)**: Depends on Phase 4 and Phase 5.
- **Phase 7 (Polish)**: Depends on Phases 3–6.

### Parallel Opportunities

- `T003` and `T004` can run in parallel after `T002`.
- `T006`, `T007`, and `T008` can run in parallel within US1.
- US1 (`T006`–`T009`) and US2 (`T010`–`T014`) can proceed in parallel once Phase 2 completes.
- `T018` and `T020` can run in parallel once core scripts are in place.

---

## Implementation Strategy

### MVP First (Phase 1 + Phase 2 + US1 + US2 Core)

1. Complete Phase 1 & Phase 2 (`linux/` isolation + 76/76 passing tests).
2. Complete Phase 3 (US1: `/install` polyglot entry point + `windows/install.ps1` / `uninstall.ps1` / `wrappers/*.cmd`).
3. Complete Phase 4 (US2: `windows/bin/dnsctl.ps1` core switching + rollback).
4. Add Phase 5 (US3: unprivileged `dns-status`, UAC relay, `Mutex` lock) and Phase 6 (US4: isolated Windows tests).
5. Finish with Phase 7 (`README.md` + `quickstart.md` validation).
