# Implementation Plan: Simplify `dns` Linux CLI to Single Source of Truth

**Branch**: `015-simplify-dns-cli` | **Date**: 2026-12-29 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/015-simplify-dns-cli/spec.md`

## Summary

Consolidate all uninstall logic into `linux/bin/dns` as the single source of truth, turn `uninstall` and `linux/uninstall.sh` into thin launchers/wrappers that delegate to `dns uninstall`, delete the duplicated `linux/lib/shared.sh` and `linux/scripts/sync-shared.sh`, remove all legacy `dnsctl`/`dns-on`/`dns-off`/`dns-set`/`dns-status` support (and associated legacy config/state/drop-in/lock/openresolv artifacts), pin remote install/uninstall downloads to a tagged release (`v1.0.0`) while preserving `DNS_BASE_URL`, harden downloads so failed/partial transfers never execute and leave the system unchanged, and update tests and bilingual documentation.

## Technical Context

**Language/Version**: Pure Bash (`#!/usr/bin/env bash`, `set -euo pipefail`, Bash 4+ associative arrays already used in `linux/bin/dns`)
**Primary Dependencies**: Standard Linux coreutils, `curl` (remote install/uninstall only), existing optional DNS managers (`openresolv`, `NetworkManager`, `systemd-resolved`). No new mandatory dependencies.
**Storage**: User-local filesystem only (`~/.local/bin/dns`, `${XDG_CONFIG_HOME:-~/.config}/dns/config`) plus runtime DNS manager artifacts under `$DNS_ROOT`.
**Testing**: Pure Bash test suite (`linux/tests/test_dns.sh`) with fake `curl`/manager shims in isolated temp directories.
**Target Platform**: Linux only (non-Linux rejected by root launchers).
**Project Type**: Single-binary user-local CLI with thin install/uninstall launchers.
**Performance Goals**: N/A (interactive CLI; remote uninstall performs a single file download).
**Constraints**: Pure Bash, no new mandatory dependencies, user-local install only, all code and comments in English.
**Scale/Scope**: 12 files touched/removed across launchers, CLI, tests, and bilingual docs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is currently an unfilled template with no project-specific principles ratified. Project constraints from the feature spec and repository conventions apply directly:
- Pure Bash, no new mandatory dependencies: **PASS**
- User-local install only: **PASS**
- All code and comments in English: **PASS**
- Single source of truth / minimal complexity (eliminates duplicated files and sync script): **PASS**
- Post-design re-check: **PASS** (no violations introduced).

## Project Structure

### Documentation (this feature)

```text
specs/015-simplify-dns-cli/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── cli-contracts.md
└── checklists/
    └── requirements.md
```

### Source Code (repository root)

```text
install                      # Root installer launcher (pinned v1.0.0, validated download)
uninstall                    # Root uninstaller launcher (pinned v1.0.0, delegates to dns uninstall)
linux/
├── bin/
│   └── dns                  # Single source of truth for CLI + uninstall (no legacy)
├── install.sh               # User-local installer for dns only (no legacy)
├── uninstall.sh             # Thin wrapper delegating to bin/dns uninstall
├── lib/shared.sh            # DELETE
├── scripts/sync-shared.sh   # DELETE
└── tests/
    └── test_dns.sh          # Retained tests + remote uninstall & download failure tests
docs/
├── linux.md                 # Updated English Linux docs
└── linux.fa.md              # Updated Persian Linux docs
README.md                    # Updated English README
README.fa.md                 # Updated Persian README
```

## Phase Breakdown

### Phase 0: Research (Complete)
- Resolved single-source delegation, `exec` vs `bash` trap cleanup, partial download validation, default release tag (`v1.0.0`), legacy removal scope, and pure-Bash remote test strategy in [research.md](research.md).

### Phase 1: Design & Contracts (Complete)
- Documented managed vs removed artifacts and download flow in [data-model.md](data-model.md).
- Documented CLI contracts for all 6 entry points in [contracts/cli-contracts.md](contracts/cli-contracts.md).
- Documented runnable validation steps in [quickstart.md](quickstart.md).

### Phase 2: Implementation Strategy (for `/speckit-tasks` & `/speckit-implement`)
1. Remove legacy artifacts/markers and `legacy_status`/`remove_legacy` branches from `linux/bin/dns` and `linux/install.sh`.
2. Replace `linux/uninstall.sh` with a thin wrapper delegating to `linux/bin/dns uninstall "$@"`.
3. Update root `install` and `uninstall` launchers: default to `v1.0.0`, preserve `DNS_BASE_URL`, validate downloads (`-s` + `bash -n`), execute with `bash` (not `exec`) so `TMP_DIR` trap always cleans up, delegate uninstall to `dns uninstall`.
4. Delete `linux/lib/shared.sh` and `linux/scripts/sync-shared.sh` (and empty parent dirs).
5. Update `linux/tests/test_dns.sh`: remove legacy/sync tests, update parity test, add tests for remote uninstall (with & without installed `dns`) and failed/partial downloads.
6. Update `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` to match.
7. Run `bash linux/tests/test_dns.sh` and `quickstart.md` checks.

## Complexity Tracking

No constitution violations. Net complexity strictly decreases (2 files deleted, ~340 lines of duplicated uninstall code removed, legacy branching removed).
