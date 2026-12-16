---
description: "Task list for Bilingual Documentation Refresh"
---

# Tasks: Bilingual Documentation Refresh

**Input**: Design documents from `/specs/010-bilingual-docs-refresh/`  
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `quickstart.md`

**Organization**: Tasks are grouped by user story to enable independent implementation and verification.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., `US1`, `US2`, `US3`)
- Exact file paths are included in every task description.

---

## Phase 1: Setup (Source Audit)

**Purpose**: Verify source-code baseline and ensure no source code files are modified.

- [X] T001 Audit `linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `windows/bin/dnsctl.ps1`, `windows/install.ps1`, `windows/uninstall.ps1`, `windows/wrappers/dnsctl.cmd`, and `install` against existing docs (recorded in `specs/010-bilingual-docs-refresh/research.md`)

---

## Phase 2: User Story 1 - Concise Bilingual Root Landing Page (Priority: P1) 🎯 MVP

**Goal**: Rewrite `README.md` and `README.fa.md` as short, clean, modern ~2-minute landing pages with matching structure, top language switchers, accurate badges, and links to detailed docs.

**Independent Test**: Verify both `README.md` and `README.fa.md` are concise, structurally identical, have working language switchers and `docs/` links, and keep code blocks/commands/comments in English.

### Implementation for User Story 1

- [X] T002 [P] [US1] Rewrite English root landing page in `README.md`
- [X] T003 [P] [US1] Rewrite Persian root landing page with RTL-safe formatting and identical structure in `README.fa.md`

**Checkpoint**: Root READMEs are complete and symmetric.

---

## Phase 3: User Story 2 - Transparent Platform Documentation Derived from Source Code (Priority: P1)

**Goal**: Rewrite `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md` with step-by-step command behavior, full files/directories tables, OS/permission/PATH changes, reboot persistence, manual revert steps, and troubleshooting for actual exit codes (`1`–`10`).

**Independent Test**: Cross-check every path, CLI option, exit code, and OS setting in all 4 `docs/` files against the source scripts.

### Implementation for User Story 2

- [X] T004 [P] [US2] Rewrite English Linux detailed guide from current Linux source scripts in `docs/linux.md`
- [X] T005 [P] [US2] Rewrite Persian Linux detailed guide with identical structure and RTL formatting in `docs/linux.fa.md`
- [X] T006 [P] [US2] Rewrite English Windows 11 detailed guide from current Windows source scripts in `docs/windows.md`
- [X] T007 [P] [US2] Rewrite Persian Windows 11 detailed guide with identical structure and RTL formatting in `docs/windows.fa.md`

**Checkpoint**: All 4 detailed platform guides are complete, accurate, and symmetric.

---

## Phase 4: User Story 3 - Code-vs-Docs Mismatch Audit & Verification (Priority: P2)

**Goal**: Verify zero source-code changes, verify all internal links and language switchers resolve, and report all code-vs-docs mismatches and any bugs found without fixing them.

**Independent Test**: Run `git status` and link/line-count verification per `specs/010-bilingual-docs-refresh/quickstart.md`.

### Verification Tasks

- [X] T008 [US3] Verify all internal markdown links and language switchers resolve across `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md`
- [X] T009 [US3] Verify zero source-code files were modified (`git diff --name-only`) and compile the mismatch report for the user

---

## Dependencies & Execution Order

- **Phase 1 (Setup)**: Complete (`T001`).
- **Phase 2 (US1)** & **Phase 3 (US2)**: All 6 file tasks (`T002`–`T007`) target separate files and can run in parallel.
- **Phase 4 (US3)**: Depends on `T002`–`T007` completion.
