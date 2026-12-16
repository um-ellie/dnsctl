---

description: "Task list for bilingual English and Persian documentation suite"
---

# Tasks: Bilingual English and Persian Documentation Suite

**Input**: Design documents from `/specs/006-bilingual-readme-docs/`
**Prerequisites**: [plan.md](file:///home/ellie/Documents/Projects/dnsctl/specs/006-bilingual-readme-docs/plan.md), [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/006-bilingual-readme-docs/spec.md), [research.md](file:///home/ellie/Documents/Projects/dnsctl/specs/006-bilingual-readme-docs/research.md), [data-model.md](file:///home/ellie/Documents/Projects/dnsctl/specs/006-bilingual-readme-docs/data-model.md), [doc-structure.md](file:///home/ellie/Documents/Projects/dnsctl/specs/006-bilingual-readme-docs/contracts/doc-structure.md)

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3)

---

## Phase 1: Setup

**Purpose**: Create documentation directory and verify clean baseline

- [X] T001 Create `docs/` directory for detailed component and system-impact documentation (`docs/`)

---

## Phase 2: User Story 1 - Concise Bilingual GitHub Landing Page (Priority: P1) 🎯 MVP

**Goal**: Short, modern, ~2-minute root `README.md` and `README.fa.md` with top language switchers and mirrored structure.

**Independent Test**: Open `README.md` and `README.fa.md`, verify top language switchers, required sections per `data-model.md` (`Root Landing Page`), and ~2-minute read length.

- [X] T002 [P] [US1] Rewrite concise English landing page per `data-model.md` (`Root Landing Page`) and `contracts/doc-structure.md` in `README.md`
- [X] T003 [P] [US1] Create mirrored fluent Persian landing page with RTL prose and LTR code blocks per `data-model.md` (`Root Landing Page`) in `README.fa.md`

---

## Phase 3: User Story 2 - Complete, Code-Verified Detailed Documentation (Priority: P2)

**Goal**: Detailed, code-accurate English and Persian guides for Linux and Windows covering step-by-step behavior, file impact tables, OS changes, privileges, persistence/reversion, and troubleshooting.

**Independent Test**: Cross-check every path, command, flag, exit code, OS change, persistence rule, and troubleshooting step against `linux/` and `windows/` scripts.

- [X] T004 [P] [US2] Write detailed English Linux guide (commands, step-by-step flow, file impact table, OS changes, persistence/reversion, troubleshooting) per `data-model.md` (`Detailed Platform Guide`) in `docs/linux.md`
- [X] T005 [P] [US2] Write mirrored Persian Linux guide with RTL prose and LTR code/paths/tables per `data-model.md` (`Detailed Platform Guide`) in `docs/linux.fa.md`
- [X] T006 [P] [US2] Write detailed English Windows 11 guide (commands, step-by-step flow, UAC/Mutex, file impact table, OS/registry changes, persistence/reversion, troubleshooting) per `data-model.md` (`Detailed Platform Guide`) in `docs/windows.md`
- [X] T007 [P] [US2] Write mirrored Persian Windows 11 guide with RTL prose and LTR code/paths/tables per `data-model.md` (`Detailed Platform Guide`) in `docs/windows.fa.md`

---

## Phase 4: User Story 3 - Code-Accurate Verification & Audit Report (Priority: P3)

**Goal**: Verify documentation-only scope, link integrity, language switchers, and report any code audit findings without modifying code.

- [X] T008 [US3] Verify all internal links and language switchers across `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md`
- [X] T009 [US3] Verify documentation-only diff (`git status --short`), root README word count, and run `quickstart.md` checks
