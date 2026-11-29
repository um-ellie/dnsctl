---

description: "Task list for Minimal Safe dnsctl Refactor"
---

# Tasks: Minimal Safe dnsctl Refactor

**Input**: Design documents from `/specs/002-minimal-safe-dnsctl/`
**Prerequisites**: [plan.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/plan.md), [spec.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/spec.md), [research.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/research.md), [data-model.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/data-model.md), [cli-contract.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/contracts/cli-contract.md), [quickstart.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/quickstart.md)

**Tests**: Automated mock-root tests in `tests/test_dnsctl.sh` are explicitly required by the specification (`FR-015`, `SC-006`) and are included per user story.

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story, while keeping `bin/dnsctl` readable, well-commented, and within ~250 lines at most (`FR-001`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Which user story this task belongs to (`[US1]`, `[US2]`, `[US3]`, `[US4]`, `[US5]`)
- Every task includes exact repository file paths

## Path Conventions

- Single-script CLI repository at repository root: `bin/dnsctl`, `install.sh`, `uninstall.sh`, `README.md`, `tests/test_dnsctl.sh`

---

## Phase 1: Setup (Scope Cleanup & Skeleton)

**Purpose**: Remove obsolete artifacts and establish the clean minimal `bin/dnsctl` structure and `tests/test_dnsctl.sh` mock-root harness.

- [X] T001 Remove legacy systemd service artifact `systemd/dnsctl.service` and empty `systemd/` directory
- [X] T002 Reset `bin/dnsctl` header, `set -euo pipefail`, single mock-root override `DNSCTL_ROOT` path definitions (removing `DNSCTL_SYSFS_NET`, `DNSCTL_TEST_DOMAIN`, `DNSCTL_TEST_ELEVATE`, `DNSCTL_LIB_ONLY`), built-in presets table (`Built-in Presets.cloudflare`, `Built-in Presets.google`, `Built-in Presets.quad9` per `data-model.md`), and distinct exit code constants (`1`–`10` per `contracts/cli-contract.md`) in `bin/dnsctl`
- [X] T003 [P] Create clean mock-root test harness skeleton (temp `DNSCTL_ROOT` dir, `PATH`-based mock shims for `resolvconf`, `nmcli`, `getent`, `sudo`, and assertion helpers) in `tests/test_dnsctl.sh`

---

## Phase 2: Foundational (Core Safety, Config & Backend Primitives)

**Purpose**: Implement core safety mechanisms (`die`, signal/temp cleanup traps, resilient config read, atomic config write, backend detection/status/apply/remove, and 3-retry lookup verification) that block all user stories.

**⚠️ CRITICAL**: No user story commands can be completed until this phase is done.

- [X] T004 Implement one-line error helper `die`, global `TMP_FILE` tracking, `ROLLBACK_ARMED` flag, and `EXIT`/`INT`/`TERM`/`HUP` `trap` handlers (including `rollback` invocation on signal) in `bin/dnsctl`
- [X] T005 Implement resilient `read_conf` (never crashes on missing, empty, unreadable, or malformed config; defaults `Configuration File.SERVERS` per `data-model.md` to `""`) and atomic `write_conf` (`mktemp` in target dir, `chmod 0644`, `chown root:root` when UID 0, `mv -f`, updating `Configuration File.SERVERS` per `data-model.md`) in `bin/dnsctl`
- [X] T006 Implement `detect_backend` (`openresolv` first via `resolvconf` excluding `resolvectl`, then running `NetworkManager` via `nmcli`), `backend_status`, `backend_active_servers` (extracting active `nameserver` or `servers=` entries per `data-model.md` `Active Runtime Override State`), `backend_apply` (`resolvconf -m 0 -x -a dnsctl` or atomic `99-dnsctl.conf` + `nmcli general reload conf`), and `backend_remove` (removing only `dnsctl`'s entry) in `bin/dnsctl`
- [X] T007 Implement `verify_lookup` running `timeout 3 getent hosts example.com` with up to 3 attempts and 1-second wait between failed attempts, plus shared `rollback` helper restoring prior active servers `A` or removing `dnsctl`'s entry in `bin/dnsctl`

**Checkpoint**: Foundational safety, config, and backend primitives ready.

---

## Phase 3: User Story 1 - Safe Temporary DNS Switching with Exact Rollback (Priority: P1) 🎯 MVP

**Goal**: Implement `dns-on` (with `cloudflare` fallback when no servers are saved) and idempotent `dns-off`, with exact previous-state rollback on apply failure, 3-retry lookup failure, or signal interrupt.

**Independent Test**: Run `dns-on` with saved servers and with missing/empty/malformed config, simulate lookup/backend failures from both `off` and `on (servers A)` states to verify exact restoration, and run `dns-off` repeatedly without altering unrelated DNS settings.

### Implementation for User Story 1

- [X] T008 [US1] Implement `cmd_on` in `bin/dnsctl` (apply `Configuration File.SERVERS` per `data-model.md` or default to `Built-in Presets.cloudflare`, capture prior `Active Runtime Override State`, arm `ROLLBACK_ARMED`, apply + 3-retry `verify_lookup`, roll back on failure, print one concise line naming servers and backend)
- [X] T009 [US1] Implement `cmd_off` in `bin/dnsctl` (idempotently remove only `dnsctl`'s `openresolv` interface or `NetworkManager` drop-in via `backend_remove`, print one concise line for disabled vs already-off states)
- [X] T010 [US1] Add initial command dispatch for `dns-on`/`on` and `dns-off`/`off` in `main` in `bin/dnsctl`

### Tests for User Story 1

- [X] T011 [P] [US1] Add mock-root tests for `dns-on` (saved servers, `cloudflare` fallback on missing/empty/unreadable/malformed config, idempotency), `dns-off` (idempotency and preserving unrelated resolvconf/NM files), and exact rollback (both `off -> A` failure and `A -> B` failure + backend command failure + 3-retry lookup behavior) in `tests/test_dnsctl.sh`

**Checkpoint**: User Story 1 (`dns-on` and `dns-off` with exact rollback) is functional and independently testable.

---

## Phase 4: User Story 2 - Server Configuration with Built-in Presets (Priority: P1)

**Goal**: Implement `dns-set <server|preset> [server...]` with strict IPv4/IPv6 validation, built-in presets (`cloudflare`, `google`, `quad9`), atomic `0644` config updates, immediate apply + rollback when active, and rejection of removed options (`--save`, `--delete`, `--persist`, `boot-sync`).

**Independent Test**: Run `dns-set` with valid IPv4/IPv6 addresses, each built-in preset, invalid IPs, unknown presets, zero args, and removed flags both while DNS is off and while DNS is active (including lookup failure rollback from servers `A` to `B`).

### Implementation for User Story 2

- [X] T012 [US2] Implement strict `is_valid_ipv4`, `is_valid_ipv6`, `is_valid_ip`, and `resolve_preset` (`Built-in Presets.cloudflare`, `Built-in Presets.google`, `Built-in Presets.quad9` per `data-model.md`) in `bin/dnsctl`
- [X] T013 [US2] Implement `cmd_set` in `bin/dnsctl` (reject missing args with exit `5` and invalid IP/unknown preset with exit `4`, apply & verify immediately with exact rollback to prior active servers `A` if currently on, atomically update `Configuration File.SERVERS` per `data-model.md` only on success, print one concise line)
- [X] T014 [US2] Wire `dns-set`/`set` dispatch in `main` and ensure removed commands/flags (`boot-sync`, `--persist`, `--save`, `--delete`, `--list`) fail with exit `1` and short usage in `bin/dnsctl`

### Tests for User Story 2

- [X] T015 [P] [US2] Add mock-root tests for `dns-set` (valid/invalid IPv4 & IPv6, built-in presets, empty args exit `5`, invalid/unknown preset exit `4`, active `A -> B` live apply + rollback preserving `A` and `/etc/dnsctl.conf`, atomic `0644` permissions, and rejection of removed options) in `tests/test_dnsctl.sh`

**Checkpoint**: User Stories 1 and 2 are both functional and independently testable.

---

## Phase 5: User Story 3 - Non-Root Status Overview (Priority: P2)

**Goal**: Implement rootless `dns-status` printing 4 concise lines (`Custom DNS`, `Servers`, `Manager`, `Lookup`) without root privileges.

**Independent Test**: Run `dns-status` unprivileged with custom DNS off and on, verifying 4 concise lines and zero elevation prompts.

### Implementation for User Story 3

- [X] T016 [US3] Implement rootless `cmd_status` in `bin/dnsctl` printing 4 lines (`Custom DNS`, `Servers`, `Manager`, `Lookup` via `timeout 3 getent hosts example.com`) and wire `dns-status`/`status` in `main`

### Tests for User Story 3

- [X] T017 [P] [US3] Add mock-root tests for unprivileged `dns-status` (4-line output, `off` and `on` states, non-root execution) in `tests/test_dnsctl.sh`

**Checkpoint**: User Story 3 (rootless status) is functional and independently testable.

---

## Phase 6: User Story 4 - Concurrency Locking, Privilege Elevation, and Help (Priority: P2)

**Goal**: Enforce `0600` `flock` mutual exclusion on `${DNSCTL_ROOT}/run/dnsctl.lock`, `sudo`-only auto-elevation (without `pkexec`), concise 2-3 line `-h`/`--help` on every command, and complete distinct exit-code coverage (`1`–`10`).

**Independent Test**: Hold `${DNSCTL_ROOT}/run/dnsctl.lock` with a background `flock` process and verify mutating commands fail immediately with exit `6`; verify `0600` lock file permissions (including tightening pre-existing `0644`); test non-root elevation with mock `sudo` and missing `sudo` (exit `2`); verify `-h`/`--help` on `dnsctl` and all 4 symlinks without root or locking.

### Implementation for User Story 4

- [X] T018 [US4] Implement `acquire_lock` using `umask 077`, `chmod 0600`, and `flock -n 9` on `Runtime Lock File` (`${DNSCTL_ROOT}/run/dnsctl.lock` per `data-model.md`, exit `6` if held) and `maybe_elevate` (`sudo` only; exit `2` if not root and `sudo` is missing) in `bin/dnsctl`
- [X] T019 [US4] Implement concise 2-3 line `print_help` for `dnsctl`, `dns-on`, `dns-off`, `dns-set`, and `dns-status` (`-h`/`--help` exiting `0` before elevation/locking) and integrate `maybe_elevate` + `acquire_lock` into mutating command dispatch in `main` in `bin/dnsctl`

### Tests for User Story 4

- [X] T020 [P] [US4] Add mock-root tests for `0600` lock file permissions (fresh and pre-existing `0644`), `flock` lock contention (exit `6`), `sudo` auto-elevation and missing-`sudo` error (exit `2`), `-h`/`--help` line count/exit `0` across all 5 names, signal interrupt rollback/exit `9`, and unknown command/option (including `-y`/`--yes`) exit `1` in `tests/test_dnsctl.sh`

**Checkpoint**: User Stories 1–4 are complete, safe, and independently testable.

---

## Phase 7: User Story 5 - Minimal Installation, Removal, and Documentation (Priority: P3)

**Goal**: Simplify `install.sh` and `uninstall.sh` to bare minimum, write concise `README.md` (with a brief generic network hook note), and test install/uninstall lifecycle against `DNSCTL_ROOT`.

**Independent Test**: Run `install.sh` and `uninstall.sh` against a temporary `DNSCTL_ROOT` (including uninstall while custom DNS is active) and verify exact installed/removed file set and restored DNS.

### Implementation for User Story 5

- [X] T021 [P] [US5] Simplify `install.sh` to bare minimum (auto-elevate via `sudo` when `DNSCTL_ROOT` unset and non-root, copy `bin/dnsctl`, create 4 symlinks `dns-on`/`dns-off`/`dns-set`/`dns-status`, create `${DNSCTL_ROOT}/etc/dnsctl.conf` mode `0644` if absent)
- [X] T022 [P] [US5] Simplify `uninstall.sh` to bare minimum (auto-elevate via `sudo` when `DNSCTL_ROOT` unset and non-root, run `dns-off` first best-effort, remove `dnsctl`, the 4 symlinks, and `${DNSCTL_ROOT}/etc/dnsctl.conf`)
- [X] T023 [P] [US5] Rewrite `README.md` concisely in English covering installation, uninstallation, usage of the 4 commands and 3 built-in presets, a short generic network hook note, and running `tests/test_dnsctl.sh`
- [X] T024 [US5] Add mock-root `install.sh` and `uninstall.sh` lifecycle tests (including active DNS restoration during uninstall and verifying no systemd/completion files created) in `tests/test_dnsctl.sh`

**Checkpoint**: All 5 user stories are implemented and testable end-to-end.

---

## Phase 8: Polish & Cross-Cutting Verification

**Purpose**: Audit line budget/readability, run static analysis and full mock-root test suite, and verify quickstart validation criteria.

- [X] T025 Audit `bin/dnsctl` line count (`<= ~250` lines), readability (short clear functions with brief comments, no dense one-liners, no `eval`, all variables quoted), and English-only text across `bin/dnsctl`, `install.sh`, `uninstall.sh`, `README.md`, and `tests/test_dnsctl.sh`
- [X] T026 Run `shellcheck` (if installed, or check availability and report accurately) on `bin/dnsctl`, `install.sh`, `uninstall.sh`, and `tests/test_dnsctl.sh`, and execute `bash tests/test_dnsctl.sh` per `specs/002-minimal-safe-dnsctl/quickstart.md`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies — starts immediately.
- **Phase 2 (Foundational)**: Depends on Phase 1 (`T001`–`T002`) — BLOCKS all user stories.
- **Phase 3 (US1)** → **Phase 4 (US2)** → **Phase 5 (US3)** → **Phase 6 (US4)**: Depend on Phase 2; because they modify the single script `bin/dnsctl`, implement them sequentially in priority order (each story's test task `[P]` in `tests/test_dnsctl.sh` can be authored once its implementation task finishes, or in parallel across separate branches/sections).
- **Phase 7 (US5)**: `install.sh` (`T021`), `uninstall.sh` (`T022`), and `README.md` (`T023`) have no dependency on Phases 3–6 and can run in parallel; `T024` depends on `T021`–`T022` and `T008`–`T009` (`dns-off` behavior during uninstall).
- **Phase 8 (Polish)**: Depends on Phases 3–7 completion.

### Parallel Opportunities

- Phase 1: `T003` (`tests/test_dnsctl.sh`) can run in parallel with `T001`–`T002`.
- Phase 7: `T021` (`install.sh`), `T022` (`uninstall.sh`), and `T023` (`README.md`) can all run in parallel.
- Across phases: Once a story's `bin/dnsctl` edits complete, its `tests/test_dnsctl.sh` test additions can be written concurrently with documentation/installer tasks (`T021`–`T023`).

---

## Parallel Example: Phase 7 (US5)

```bash
# Launch installer, uninstaller, and documentation tasks together:
Task: "T021 [P] [US5] Simplify install.sh"
Task: "T022 [P] [US5] Simplify uninstall.sh"
Task: "T023 [P] [US5] Rewrite README.md"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 (Setup: remove `systemd/dnsctl.service`, reset `bin/dnsctl` skeleton & `tests/test_dnsctl.sh` harness).
2. Complete Phase 2 (Foundational: traps, resilient/atomic config, backends, 3-retry lookup & rollback).
3. Complete Phase 3 (US1: `dns-on`, `dns-off`, exact rollback, and US1 tests).
4. **STOP and VALIDATE**: Run US1 mock-root tests to confirm safe switching and rollback.

### Incremental Delivery

1. Setup + Foundational → Core safety primitives ready.
2. Add US1 (`dns-on` / `dns-off`) → Verify MVP rollback & idempotency.
3. Add US2 (`dns-set` & presets) → Verify IPv4/IPv6 validation and active A→B rollback.
4. Add US3 (`dns-status`) → Verify rootless 4-line status.
5. Add US4 (`flock`, `sudo`, `--help`, exit codes) → Verify concurrency, `0600` lock permissions, & elevation safety.
6. Add US5 (`install.sh`, `uninstall.sh`, `README.md`) + Polish (`shellcheck`, full `tests/test_dnsctl.sh`).
