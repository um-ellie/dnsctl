# Tasks: Simplify `dns` Linux CLI to Single Source of Truth

**Input**: Design documents from `specs/015-simplify-dns-cli/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contracts.md`, `quickstart.md`

**Tests**: Test updates and new tests are explicitly requested in the feature specification (FR-010).

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., `[US1]`, `[US2]`, `[US3]`, `[US4]`)
- Include exact file paths in descriptions

## Phase 1: Setup

**Purpose**: Confirm baseline syntax and test status before refactoring

- [X] T001 Inspect current test baseline and verify no uncommitted conflicting changes via `git status` and `bash linux/tests/test_dns.sh`

---

## Phase 2: User Story 1 - Single-Source Uninstall via Any Entry Point (Priority: P1) 🎯 MVP

**Goal**: Make `linux/bin/dns` the sole implementation of uninstall behavior, delegate local and remote uninstall entry points exclusively to it, and delete the duplicated shared source file and sync script.

**Independent Test**: Run `dns uninstall`, `./uninstall`, `./linux/uninstall.sh`, and remote uninstall (via stubbed `curl` + `DNS_BASE_URL`) both with and without an installed `dns` binary, including `--dry-run`. Confirm identical output, exit codes, and verification.

- [X] T002 [P] [US1] Delete duplicated shared source `linux/lib/shared.sh` and sync script `linux/scripts/sync-shared.sh` (and remove empty `linux/lib/` and `linux/scripts/` directories)
- [X] T003 [P] [US1] Replace `linux/uninstall.sh` with a thin wrapper that fails cleanly if `linux/bin/dns` is missing and otherwise runs `exec bash "$SCRIPT_DIR/bin/dns" uninstall "$@"`
- [X] T004 [P] [US1] Update root `uninstall` launcher to delegate locally to `linux/bin/dns uninstall "$@"` and in remote mode download `linux/bin/dns` into a temp dir and invoke its `uninstall` command (working whether or not `~/.local/bin/dns` exists)

**Checkpoint**: Only `linux/bin/dns` contains uninstall implementation logic; all uninstall entry points delegate to it.

---

## Phase 3: User Story 2 - Legacy `dnsctl` Artifact Support Removed (Priority: P2)

**Goal**: Remove all legacy `dnsctl`, `dns-on`, `dns-off`, `dns-set`, and `dns-status` support (and associated legacy config, drop-in, resolved-state, lock, and openresolv interface artifacts), including detection, warnings, reversion, cleanup, and sync markers.

**Independent Test**: Place legacy `dnsctl`/`dns-*` and legacy config/state/lock/drop-in files in a test environment. Run install, status, off, and uninstall. Confirm zero legacy warnings and that all legacy files remain untouched while current `dns` artifacts continue to work identically.

- [X] T005 [P] [US2] Remove `# BEGIN GENERATED:`/`# END GENERATED:` markers, all `LEGACY_*` constants, `legacy_status`/`remove_legacy` backend ops, and all legacy checks/warnings/cleanup/help text from `linux/bin/dns` while keeping all non-legacy `dns` behavior intact
- [X] T006 [P] [US2] Remove `# BEGIN GENERATED:`/`# END GENERATED:` legacy block and legacy file detection/warnings from `linux/install.sh`

**Checkpoint**: Zero legacy artifact support or generated sync markers remain in `linux/bin/dns` and `linux/install.sh`.

---

## Phase 4: User Story 3 - Pinned Release Downloads & Safe Failure Handling (Priority: P2)

**Goal**: Pin remote `install` and `uninstall` defaults to tagged release `v1.0.0` (preserving `DNS_BASE_URL` override) and ensure failed or partial downloads never execute anything, clean up temp directories, and leave the system unchanged.

**Independent Test**: Invoke remote `install` and `uninstall` with a fake `curl` in `PATH` and `DNS_BASE_URL`: confirm default URL targets `v1.0.0`, `DNS_BASE_URL` overrides it, and simulated failed/empty/truncated downloads exit non-zero without executing anything or modifying files/DNS state.

- [X] T007 [P] [US3] Update root `install` launcher to default `BASE_URL` to `https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0` (honoring `DNS_BASE_URL`), validate both downloaded files exist, are non-empty (`-s`), and pass `bash -n`, and run `bash "$TMP_DIR/install.sh" "$@"` (not `exec`) so the `EXIT` trap always removes `TMP_DIR`
- [X] T008 [US3] Finalize root `uninstall` launcher to default `BASE_URL` to `https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0` (honoring `DNS_BASE_URL`), validate downloaded `dns` exists, is non-empty (`-s`), and passes `bash -n`, and run `bash "$TMP_DIR/dns" uninstall "$@"` (not `exec`) so the `EXIT` trap always removes `TMP_DIR` (depends on T004)

**Checkpoint**: Both remote launchers default to `v1.0.0`, preserve `DNS_BASE_URL`, validate all downloads before execution, and always clean up temp directories.

---

## Phase 5: User Story 4 - Up-to-Date Documentation and Test Suite (Priority: P3)

**Goal**: Update the automated test suite and all four bilingual documentation files to match the single-source, legacy-free, tagged-release behavior.

**Independent Test**: Run `bash linux/tests/test_dns.sh` and verify all four docs (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`) agree with implemented behavior with zero outdated references.

- [X] T009 [US4] Update `linux/tests/test_dns.sh`: remove legacy assertions and `test_shared_sync_check`, update `test_install_single_command_and_legacy_warn` and `test_uninstall_parity`, verify legacy files remain untouched during install/status/off/uninstall, and add pure-Bash tests using a `curl` shim for (a) remote uninstall with `dns` installed, (b) remote uninstall with `dns` already deleted, (c) failed download, and (d) partial/truncated download leaving the system unchanged (depends on T002–T008)
- [X] T010 [P] [US4] Update `README.md` to match single-source uninstall, removal of legacy support, pinned `v1.0.0` remote URLs, and `DNS_BASE_URL` override
- [X] T011 [P] [US4] Update `README.fa.md` to match `README.md` changes (single-source uninstall, removal of legacy support, pinned `v1.0.0` remote URLs, `DNS_BASE_URL` override)
- [X] T012 [P] [US4] Update `docs/linux.md` to remove legacy/shared/sync references and document thin uninstall wrappers, `v1.0.0` default URL, and validated download behavior
- [X] T013 [P] [US4] Update `docs/linux.fa.md` to match `docs/linux.md` changes

**Checkpoint**: Test suite and bilingual documentation are aligned with the simplified codebase.

---

## Phase 6: Polish & Cross-Cutting Verification

**Purpose**: Confirm syntax, tests, file removals, and grep hygiene per `quickstart.md`

- [X] T014 Run `bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh` and fix any syntax issue
- [X] T015 Run `bash linux/tests/test_dns.sh` and confirm all tests pass
- [X] T016 Run `quickstart.md` grep/existence checks confirming `linux/lib/shared.sh` and `linux/scripts/sync-shared.sh` are gone and no stray `GENERATED:`, `LEGACY_`, or legacy command references remain in code, tests, or docs

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: Starts immediately.
- **Phase 2 (US1)**, **Phase 3 (US2)**, **Phase 4 (US3)**: Mostly independent and touch disjoint files; T008 refines `uninstall` right after T004.
- **Phase 5 (US4)**: T009 depends on T002–T008 (code complete); T010–T013 (docs) can run in parallel with each other and with T009.
- **Phase 6 (Polish)**: Depends on Phases 2–5 completing.

### Parallel Opportunities

- T002, T003, T004, T005, T006, T007 all touch different files and can be executed in parallel.
- T010, T011, T012, T013 (4 docs files) can all be edited in parallel.

### Suggested MVP Scope

- **Phase 2 (US1)** delivers the core architectural simplification (single-source uninstall, deleting `shared.sh` and `sync-shared.sh`).
- Phases 3–6 complete legacy removal, pinned/safe downloads, tests, docs, and verification.
