---

description: "Task list for fixing uninstaller cleanup and documenting MIT license"
---

# Tasks: Fix Uninstaller Cleanup & Document MIT License

**Input**: Design documents from `/specs/007-fix-audit-findings/`
**Prerequisites**: [plan.md](file:///home/ellie/Documents/Projects/dnsctl/specs/007-fix-audit-findings/plan.md), [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/007-fix-audit-findings/spec.md), [research.md](file:///home/ellie/Documents/Projects/dnsctl/specs/007-fix-audit-findings/research.md), [data-model.md](file:///home/ellie/Documents/Projects/dnsctl/specs/007-fix-audit-findings/data-model.md)

## Format: `[ID] [P?] [Story] Description`

---

## Phase 1: User Story 1 - Clean Uninstallation Without Leftover Runtime Files (Priority: P1) 🎯 MVP

- [X] T001 [P] [US1] Update `linux/uninstall.sh` to remove `${ROOT}/run/dnsctl.lock` and `${ROOT}/run/dnsctl.resolved.state` alongside `${ROOT}/etc/dnsctl.conf` via a shared `remove_privileged_file` helper in `linux/uninstall.sh`
- [X] T002 [P] [US1] Update `windows/uninstall.ps1` to verify `%ProgramData%\dnsctl` removal and emit a clear warning on stderr if the directory remains in `windows/uninstall.ps1`
- [X] T003 [US1] Add automated test assertions verifying `uninstall.sh` removes `dnsctl.lock` and `dnsctl.resolved.state` in `linux/tests/test_dnsctl.sh`

## Phase 2: User Story 2 - Accurate MIT License & Updated Documentation (Priority: P2)

- [X] T004 [P] [US2] Update License section (and badge) in `README.md` and `README.fa.md` to link to `LICENSE` (MIT License)
- [X] T005 [P] [US2] Update uninstall cleanup notes and file-impact tables in `docs/linux.md` and `docs/linux.fa.md`
- [X] T006 [P] [US2] Update uninstall cleanup notes in `docs/windows.md` and `docs/windows.fa.md`

## Phase 3: Validation

- [X] T007 Run `bash linux/tests/test_dnsctl.sh` and verify all tests pass with zero regressions
