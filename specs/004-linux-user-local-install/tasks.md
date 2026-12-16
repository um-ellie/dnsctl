---

description: "Task list for User-Local Linux Installation (~/.local)"
---

# Tasks: User-Local Linux Installation (`~/.local`)

**Input**: Design documents from `specs/004-linux-user-local-install/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `quickstart.md`

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (`US1`, `US2`)

---

## Phase 1: User Story 1 - Rootless Installation in User `.local` Directory (Priority: P1) 🎯 MVP

**Goal**: Install `dnsctl` and its 4 command symlinks into `~/.local/bin` without requiring `sudo`, and warn if `~/.local/bin` is not on `PATH`.

**Independent Test**: Run `HOME="$(mktemp -d)" bash linux/install.sh` as a non-root user and verify `~/.local/bin/dnsctl` and the 4 symlinks are created without root prompts.

- [X] T001 [P] [US1] Update `linux/install.sh` to install `dnsctl` and symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`) into `${DNSCTL_BIN_DIR:-${HOME}/.local/bin}` without `sudo`, and print a `PATH` hint if `$BIN_DIR` is not in `$PATH`
- [X] T002 [P] [US1] Update `linux/tests/test_dnsctl.sh` install lifecycle tests to use an isolated `HOME` (`$tdir/home/.local/bin`) and verify rootless installation and `PATH` behavior

**Checkpoint**: Rootless `~/.local/bin` installation works cleanly.

---

## Phase 2: User Story 2 - Clean User-Local Uninstallation (Priority: P2)

**Goal**: Uninstall `dnsctl` from `~/.local/bin` cleanly, running `dns-off` only if custom DNS is active, and removing user-local files.

**Independent Test**: Run `HOME="$tdir/home" DNSCTL_ROOT="$tdir/root" bash linux/uninstall.sh` with active custom DNS and verify `dns-off` restores DNS first and `~/.local/bin/dns*` files are removed.

- [X] T003 [US2] Update `linux/uninstall.sh` to remove files from `${DNSCTL_BIN_DIR:-${HOME}/.local/bin}`, check `dns-status` first so `dns-off` is only invoked when custom DNS is `on`, and clean `/etc/dnsctl.conf` if present and writable/elevated
- [X] T004 [US2] Update `linux/tests/test_dnsctl.sh` uninstall lifecycle assertions for `~/.local/bin` and run `bash linux/tests/test_dnsctl.sh` to verify 100% pass rate

**Checkpoint**: User-local install and uninstall are both verified end-to-end.

---

## Phase 3: Polish & Cross-Cutting Concerns

**Purpose**: Update documentation and verify root `install` + `quickstart.md`.

- [X] T005 [P] Update `README.md` (English & فارسی) to reflect `~/.local/bin` installation (no `sudo` needed for `linux/install.sh` or `linux/uninstall.sh` when DNS is off)
- [X] T006 Run `quickstart.md` validation (`bash -n` syntax checks, `HOME="$T" bash ./install`, and `bash linux/tests/test_dnsctl.sh`)

---

## Dependencies & Execution Order

- `T001` and `T002` can run in parallel.
- `T003` and `T004` follow `T001`–`T002`.
- `T005` can run in parallel with `T003`–`T004`.
- `T006` runs last.
