# Tasks: Remove Windows Support (Linux-Only)

**Input**: Design documents from `/specs/012-remove-windows-support/`  
**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [contracts/installer-contract.md](contracts/installer-contract.md), [quickstart.md](quickstart.md)

**Tests**: Included for the top-level installer per `FR-011` and `SC-004` (`linux/tests/test_dnsctl.sh`).

**Organization**: Tasks are grouped by user story so each story can be completed and verified independently.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story label (`US1`, `US2`, `US3`, `US4`) — omitted in Setup and Polish phases
- Exact repository-relative file paths are included in every task

---

## Phase 1: Setup

**Purpose**: Confirm baseline repository state and exact change scope before modifying or deleting files.

- [X] T001 Verify baseline `git status -s` and confirm target deletion/edit paths match `specs/012-remove-windows-support/plan.md` (excluding `.specify/`, `linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `.gitignore`, and historical `specs/001-*`–`specs/011-*`)

**Checkpoint**: Baseline scope confirmed. No blocking foundational phase is required; all user story file operations are independent.

---

## Phase 2: User Story 1 - Complete Removal of Windows Artifacts and Entry Points (Priority: P1) 🎯 MVP

**Goal**: Completely delete all Windows code, installers, uninstallers, wrappers, tests, and Windows platform guides.

**Independent Test**: Confirm `windows/`, `docs/windows.md`, and `docs/windows.fa.md` no longer exist in the repository tree (`SC-001`).

- [X] T002 [P] [US1] Delete `windows/bin/dnsctl.ps1`, `windows/install.ps1`, `windows/uninstall.ps1`, `windows/wrappers/dnsctl.cmd`, `windows/tests/test_dnsctl.ps1`, and remove the empty `windows/` directory tree
- [X] T003 [P] [US1] Delete English and Persian Windows guides `docs/windows.md` and `docs/windows.fa.md`
- [X] T004 [US1] Verify `windows/`, `docs/windows.md`, and `docs/windows.fa.md` are completely absent from the repository

**Checkpoint**: Zero Windows-specific files remain in the repository.

---

## Phase 3: User Story 2 - Linux-Only Installer Enforcement (Priority: P1)

**Goal**: Convert the top-level `install` entry point into a clean, Linux-only Bash installer that rejects every non-Linux OS without downloads or file changes.

**Independent Test**: Inspect line 1 shebang, run `bash -n install`, confirm executable mode `0755`, and verify Linux/non-Linux dispatch against `specs/012-remove-windows-support/contracts/installer-contract.md`.

- [X] T005 [US2] Rewrite `install` per `specs/012-remove-windows-support/contracts/installer-contract.md`: strip lines 1–12 (`CMDBLOCK` batch preamble), start line 1 with `#!/usr/bin/env bash`, update header comment to Linux-only, keep the `Linux` local and remote `curl` download branches (`DNSCTL_BASE_URL`, `mktemp -d`, `EXIT` trap), remove the `MINGW*|MSYS*|CYGWIN*` branch, change the `*)` error message to `Error: Unsupported OS (%s). Only Linux is supported.` exiting `1`, and preserve mode `0755` with LF line endings
- [X] T006 [US2] Validate `install` starts with `#!/usr/bin/env bash`, is executable (`test -x install`), and passes syntax checking (`bash -n install`)

**Checkpoint**: Top-level `install` is a valid, executable, single-purpose Linux-only Bash installer.

---

## Phase 4: User Story 3 - Linux-Only Bilingual Documentation (Priority: P2)

**Goal**: Remove every Windows and cross-platform reference from all remaining English and Persian documentation with zero broken links and full EN/FA parity.

**Independent Test**: Verify all internal relative Markdown links in `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` resolve to existing files and review EN/FA symmetry and RTL/LTR formatting (`SC-003`, `SC-006`).

- [X] T007 [P] [US3] Update `README.md` to Linux-only: update summary and badge (`platform-Linux-blue`), remove Windows clauses from Key Features and Requirements, remove Command Prompt / PowerShell / Git Bash-on-Windows / local Windows install instructions, remove Windows uninstall command, and remove the Windows guide link from Detailed Documentation
- [X] T008 [P] [US3] Update `README.fa.md` symmetrically with `README.md` to Linux-only (preserving `<div dir="rtl">`, Persian RTL prose, and English LTR commands/code blocks), removing all Windows clauses, badge segment, requirements, install/uninstall lines, and Windows guide link
- [X] T009 [P] [US3] Update `docs/linux.md` (component table row for `install`) to replace `"Polyglot launcher"` with Linux-only installer wording
- [X] T010 [P] [US3] Update `docs/linux.fa.md` (component table row for `install`) to replace `"راه‌انداز چندسکویی"` with Persian Linux-only installer wording
- [X] T011 [US3] Check all relative Markdown links across `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` resolve to existing files and confirm EN/FA structural parity

**Checkpoint**: All remaining bilingual documentation accurately reflects Linux-only support with zero broken links.

---

## Phase 5: User Story 4 - Unchanged Linux Behavior & Automated Verification (Priority: P2)

**Goal**: Verify all existing Linux functionality passes unchanged and add automated coverage for the Linux-only root `install` script.

**Independent Test**: Run `bash linux/tests/test_dnsctl.sh` and confirm every existing and new assertion passes with exit code `0` (`SC-004`, `SC-005`).

- [X] T012 [US4] Add isolated `test_root_installer_linux_only()` to `linux/tests/test_dnsctl.sh` (and call it in the main test runner) using a temporary `PATH` containing a stub `uname` and a failing stub `curl` to verify `"$REPO_DIR/../install"` succeeds for `Linux` in an isolated `HOME` and exits `1` with `Error: Unsupported OS (<OS>). Only Linux is supported.` on stderr (without invoking `curl` or modifying `$HOME`) for `MINGW64_NT-10.0`, `MSYS_NT-10.0`, `CYGWIN_NT-10.0`, `Darwin`, `FreeBSD`, and `unknown`
- [X] T013 [US4] Execute `bash linux/tests/test_dnsctl.sh` and verify 100% of existing Linux tests and `test_root_installer_linux_only()` pass

**Checkpoint**: Linux behavior is verified regression-free and root `install` enforcement is covered by automated tests.

---

## Phase 6: Polish & Cross-Cutting Validation

**Purpose**: Final cross-cutting audit against `specs/012-remove-windows-support/quickstart.md` and diff scope review.

- [X] T014 Run the negative grep audit from `specs/012-remove-windows-support/quickstart.md` across `install`, `linux`, `README.md`, `README.fa.md`, and `docs` to confirm zero active Windows or cross-platform references remain (`SC-002`)
- [X] T015 Review `git status -s` and `git diff --stat` to confirm only planned files were deleted/modified and no changes touched `.specify/`, `linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `.gitignore`, or `specs/001-*`–`specs/011-*`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies — run first.
- **Phase 2 (US1)**, **Phase 3 (US2)**, **Phase 4 (US3)**: Independent of each other; can execute in parallel after Phase 1.
- **Phase 5 (US4)**: Depends on Phase 3 (`install` rewrite complete before running `test_root_installer_linux_only()`).
- **Phase 6 (Polish)**: Depends on Phases 2, 3, 4, and 5 being complete.

### User Story Dependencies

- **US1 (P1)**: Independent — deletes `windows/` and `docs/windows*.md`.
- **US2 (P1)**: Independent — updates `install`.
- **US3 (P2)**: Independent — edits `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md` (link verification `T011` expects `T003` done or confirms removed targets).
- **US4 (P2)**: Depends on US2 (`T005`) so root-installer tests validate the final `install` script.

### Parallel Opportunities

- After `T001`, run `T002`, `T003`, `T005`, `T007`, `T008`, `T009`, and `T010` in parallel (all touch disjoint files/directories).
- Once `T005` finishes, `T006` and `T012` can proceed immediately, followed by `T013`.
- Once `T007`–`T010` and `T003` finish, run `T011`.
- Finally run `T014` and `T015` together to close out validation.

---

## Parallel Example: Maximum Concurrency After Setup

```text
# Batch 1 (disjoint files):
- T002 [US1] Delete windows/* tree
- T003 [US1] Delete docs/windows.md and docs/windows.fa.md
- T005 [US2] Rewrite install as Linux-only Bash
- T007 [US3] Update README.md
- T008 [US3] Update README.fa.md
- T009 [US3] Update docs/linux.md
- T010 [US3] Update docs/linux.fa.md

# Batch 2 (verification & test addition):
- T004 [US1] Verify Windows files removed
- T006 [US2] Validate install shebang, mode, syntax
- T011 [US3] Verify Markdown links and EN/FA parity
- T012 [US4] Add test_root_installer_linux_only() to linux/tests/test_dnsctl.sh

# Batch 3 (full suite & final audit):
- T013 [US4] Run bash linux/tests/test_dnsctl.sh
- T014 Run negative grep audit
- T015 Review git status -s and git diff --stat
```

---

## Implementation Strategy

### MVP First (US1 + US2)

1. Complete Phase 1 (`T001`).
2. Complete Phase 2 (`US1`: remove all Windows files) and Phase 3 (`US2`: make `install` Linux-only).
3. Validate `SC-001` and `install` contract before finishing docs/tests.

### Full Delivery

1. Complete `US3` (bilingual docs cleanup + link check).
2. Complete `US4` (add root-installer test + run full Linux test suite).
3. Complete Phase 6 (`T014`, `T015`) negative grep and diff scope audits.

---

## Notes

- Every task references exact file paths and avoids touching `.specify/`, `linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `.gitignore`, or historical `specs/001-*`–`specs/011-*`.
- Mark tasks `[x]` as each completes during `/speckit-implement`.
