# Implementation Plan: Remove Windows Support (Linux-Only)

**Branch**: `012-remove-windows-support` | **Date**: 2026-12-22 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/012-remove-windows-support/spec.md)

**Input**: Feature specification from `/specs/012-remove-windows-support/spec.md`

## Summary

Completely remove all Windows support artifacts (`windows/` directory, `docs/windows.md`, `docs/windows.fa.md`), rewrite the root `install` launcher as a pure Linux-only Bash installer that rejects every non-Linux OS cleanly, update all bilingual documentation (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`) to reflect Linux-only support with zero cross-platform wording or broken links, and add an isolated root-installer verification test to `linux/tests/test_dnsctl.sh`—leaving all existing Linux runtime behavior and paths untouched.

## Technical Context

**Language/Version**: Bash 4+ (installer & tests), Markdown (GFM with RTL support for Persian docs)  
**Primary Dependencies**: None (existing test suite uses standard GNU coreutils)  
**Storage**: N/A (no new files/state introduced; no data entities modified)  
**Testing**: Existing isolated Bash suite `linux/tests/test_dnsctl.sh` extended with `test_root_installer_linux_only()`, plus grep audit, syntax check (`bash -n`), and Markdown link verification  
**Target Platform**: Linux only  
**Project Type**: CLI tool & documentation  
**Performance Goals**: Zero regression in Linux command execution and test runtime  
**Constraints**: Preserve `linux/` directory layout and all Linux CLI/exit-code behavior; preserve `.specify/` scaffolding and historical `specs/` archives; maintain EN/FA documentation symmetry and RTL/LTR formatting; keep `install` executable (`0755`) with LF line endings  
**Scale/Scope**: 7 files deleted (entire `windows/` tree + 2 Windows docs), 6 files modified (`install`, `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, `linux/tests/test_dnsctl.sh`)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` is an unfilled template; no project-specific constitution gates restrict this plan.
- **Pre-research gate**: PASS (scope strictly bounded to Windows removal, zero runtime changes to Linux DNS logic, no unresolved ambiguities).
- **Post-design gate**: PASS (minimal, direct edits; no unnecessary abstractions; `contracts/installer-contract.md` clearly specifies the sole public interface change; automated verification covers both Linux acceptance and non-Linux rejection).

## Project Structure

### Documentation (this feature)

```text
specs/012-remove-windows-support/
├── spec.md                          # Feature specification
├── checklists/
│   └── requirements.md              # Specification quality checklist
├── plan.md                          # This file (/speckit-plan output)
├── research.md                      # Phase 0 repository audit & decisions
├── contracts/
│   └── installer-contract.md        # Phase 1 root installer CLI contract
├── quickstart.md                    # Phase 1 validation guide
└── tasks.md                         # Phase 2 output (/speckit-tasks)
```

*(Note: `data-model.md` is omitted because this feature introduces no data entities, schemas, or persistent state changes.)*

### Source Code (repository root)

```text
# Deleted
windows/                             # Entire directory removed:
├── bin/dnsctl.ps1                   #   DELETE
├── install.ps1                      #   DELETE
├── tests/test_dnsctl.ps1            #   DELETE
├── uninstall.ps1                    #   DELETE
└── wrappers/dnsctl.cmd              #   DELETE
docs/
├── windows.md                       #   DELETE
└── windows.fa.md                    #   DELETE

# Modified
install                              # Rewrite: strip CMDBLOCK & Windows branch; Linux-only Bash
README.md                            # Update: Linux-only badges, features, install, uninstall, links
README.fa.md                         # Update: symmetric Persian Linux-only updates (RTL/LTR preserved)
docs/linux.md                        # Update: replace "Polyglot launcher" wording with Linux-only
docs/linux.fa.md                     # Update: replace "راه‌انداز چندسکویی" wording with Linux-only
linux/tests/test_dnsctl.sh           # Add: isolated test_root_installer_linux_only()

# Preserved unchanged
linux/bin/dnsctl                     # Core Linux CLI (untouched)
linux/install.sh                     # Linux user-local installer (untouched)
linux/uninstall.sh                   # Linux uninstaller (untouched)
LICENSE                              # License file (untouched)
.gitignore                           # Generic OS ignore rules (untouched)
.specify/                            # Spec-kit scaffolding (untouched)
specs/001-* .. specs/011-*           # Historical archive (untouched; 011 superseded)
```

**Structure Decision**: Keep the existing `linux/` directory layout intact to preserve backward compatibility for local and remote Linux installation commands, delete `windows/` and `docs/windows*.md` completely, and update `install`, bilingual documentation, and the Linux test suite in place.

## Design Overview

1. **Repository cleanup**: Remove the entire `windows/` directory tree (5 files) and both Windows documentation guides (`docs/windows.md`, `docs/windows.fa.md`). See [research.md](research.md).
2. **Root installer (`install`)**: Strip the 12-line `CMDBLOCK` batch preamble, start directly with `#!/usr/bin/env bash`, keep the `Linux` local/remote branches intact (including `DNSCTL_BASE_URL` and `mktemp -d` cleanup trap), remove the `MINGW*|MSYS*|CYGWIN*` branch, and emit `Error: Unsupported OS (%s). Only Linux is supported.` to stderr with exit code `1` for any non-Linux OS. See [contracts/installer-contract.md](contracts/installer-contract.md).
3. **Bilingual documentation**:
   - `README.md` & `README.fa.md`: Change platform badge to `platform-Linux-blue`; remove Windows clauses from intro, features, requirements, quick install (removing CMD, PowerShell, Git Bash-on-Windows, and local Windows lines), uninstall, and detailed documentation links. Preserve `README.fa.md` `<div dir="rtl">` wrapper and English LTR code blocks.
   - `docs/linux.md` & `docs/linux.fa.md`: Update the `install` component table row to describe a Linux-only installer instead of a polyglot/cross-platform launcher.
4. **Automated verification**: Add `test_root_installer_linux_only()` to `linux/tests/test_dnsctl.sh` using a stubbed `uname` and failing stub `curl` in an isolated temp `PATH`/`HOME` to verify both local Linux delegation and clean rejection of `MINGW64_NT-10.0`, `MSYS_NT-10.0`, `CYGWIN_NT-10.0`, `Darwin`, `FreeBSD`, and `unknown`. Follow [quickstart.md](quickstart.md) for final end-to-end checks.

## Complexity Tracking

No constitution violations.
