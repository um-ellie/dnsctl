# Feature Specification: Bilingual Documentation Refresh

**Feature Branch**: `010-bilingual-docs-refresh`  
**Created**: 2026-12-16  
**Status**: Draft  
**Input**: User description: "Rewrite and reorganize all README documentation of this project into a professional, clean, modern, bilingual (English and Persian) documentation set derived strictly from the source code."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Concise Bilingual Root Landing Page (Priority: P1)

A new user visits the repository on GitHub and reads either the English (`README.md`) or Persian (`README.fa.md`) root README. Within two minutes, they understand what `dnsctl` does, its requirements, how to install it, basic usage (`dns-set`, `dns-on`, `dns-off`, `dns-status`), how to uninstall it, and where to find detailed platform documentation.

**Why this priority**: The root README is the primary entry point for every new user; keeping it focused, accurate, and bilingual ensures immediate clarity without overwhelming detail.

**Independent Test**: Review both `README.md` and `README.fa.md` side by side to confirm identical structure/facts, working language switcher links, working links to `docs/`, accurate badges, and ~2-minute read length.

**Acceptance Scenarios**:

1. **Given** a user opens `README.md`, **When** they click the language switcher at the top, **Then** it links to `README.fa.md` (and vice versa).
2. **Given** a user reads either root README, **When** they scan its sections, **Then** it contains only: project name, one-line description, key features, requirements, quick install, basic usage, uninstall, links to detailed docs, and license reference.
3. **Given** a user reads `README.fa.md`, **When** viewed on GitHub, **Then** Persian prose renders naturally right-to-left while all commands, paths, and code blocks (including comments inside code blocks) remain English and left-to-right.

---

### User Story 2 - Transparent Platform Documentation Derived from Source Code (Priority: P1)

Before running `dnsctl` on Linux or Windows 11, a user opens the detailed platform guide (`docs/linux.md` / `docs/linux.fa.md` or `docs/windows.md` / `docs/windows.fa.md`) to inspect exact command behavior, every file and directory touched, every OS/permission/PATH change, reboot persistence, rollback/manual revert steps, and troubleshooting for actual exit codes and error paths.

**Why this priority**: Users granting root/Administrator privileges to a network configuration tool need complete transparency on what changes are made and how to revert them.

**Independent Test**: Cross-check every file path, CLI option, exit code, OS setting, and revert procedure in `docs/linux*.md` and `docs/windows*.md` against the actual scripts (`linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, `windows/bin/dnsctl.ps1`, `windows/install.ps1`, `windows/uninstall.ps1`, `windows/wrappers/dnsctl.cmd`, `install`) with zero discrepancies.

**Acceptance Scenarios**:

1. **Given** a user inspects `docs/linux.md` or `docs/windows.md`, **When** they check the files/directories table, **Then** every path created, read, modified, or deleted by the CLI, installer, and uninstaller is listed with its full path, purpose, and lifecycle trigger.
2. **Given** a user checks OS changes and persistence, **When** they read the platform guide, **Then** they see which actions require root/Administrator elevation, which settings persist across reboot, how prior DNS is backed up/restored, and how to manually revert anything if automatic rollback or uninstall cannot run.
3. **Given** a user encounters an error exit code (`1`–`10`), **When** they consult the troubleshooting section, **Then** every documented failure mode corresponds directly to an error condition in the source code.

---

### User Story 3 - Code-vs-Docs Mismatch Audit and Zero Code Mutation (Priority: P2)

During the documentation rewrite, any contradictions between existing documentation and current source code (for example, newly added `--fast` on `dns-status`, updated `verify_lookup` behavior, or `uninstall.sh` cleanup behavior) are documented accurately from the code and reported to the user, without modifying any source code or program behavior.

**Why this priority**: Guarantees documentation truthfulness while respecting the strict documentation-only scope.

**Independent Test**: `git diff --stat` shows changes only to documentation (and spec artifacts), with zero edits to `.sh`, `.ps1`, `.cmd`, or `install` scripts.

**Acceptance Scenarios**:

1. **Given** existing docs lag behind or contradict current code, **When** the rewrite is complete, **Then** all docs reflect the current source code and a summary of mismatches found is reported to the user.
2. **Given** the documentation-only constraint, **When** implementation finishes, **Then** no source code or test files are modified.

---

### Edge Cases

- What if an action (such as removing `%ProgramData%\dnsctl` on Windows without elevation during uninstall, or reverting manual edits) cannot be completed automatically? The detailed docs must explicitly state when manual intervention is required and provide exact commands.
- What if Persian markdown mixes inline code/paths with RTL prose? Proper HTML/Markdown RTL wrapping (`dir="rtl"` where appropriate on GitHub) or clean LTR isolation ensures paths and flags do not scramble visually.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Provide paired English and Persian files for every document: `README.md` ↔ `README.fa.md`, `docs/linux.md` ↔ `docs/linux.fa.md`, and `docs/windows.md` ↔ `docs/windows.fa.md`, each with a top language switcher link to its counterpart.
- **FR-002**: Ensure English and Persian counterparts share the exact same section structure and factual information, with natural, fluent Persian prose and English-only commands, paths, and code blocks (including comments inside code blocks).
- **FR-003**: Keep `README.md` and `README.fa.md` concise (~2-minute read) containing only: project name, one-line description, key features, requirements, quick install, basic usage, uninstall, links to detailed docs, and license.
- **FR-004**: Document in `docs/linux*.md` and `docs/windows*.md` the step-by-step behavior of every command (`dns-set`, `dns-on`, `dns-off`, `dns-status`, `dnsctl presets`, flags `--no-verify`, `--fast`, `-h`/`--help`), installer (`install`, `linux/install.sh`, `windows/install.ps1`), and uninstaller (`linux/uninstall.sh`, `windows/uninstall.ps1`).
- **FR-005**: Include a complete table in each detailed guide listing every file and directory created, read, modified, or deleted, with full path, purpose, and when it happens.
- **FR-006**: Document every OS change (network/DNS manager configuration, permissions/file modes, `PATH` edits, root/sudo or UAC/Administrator requirements), reboot persistence, backup/snapshot mechanism, and automatic + manual revert steps.
- **FR-007**: Document troubleshooting for actual failure cases and exit codes (`1`–`10`) present in the source code.
- **FR-008**: Derive all documentation strictly from current source code, report any mismatches found against old docs (and any bugs observed without fixing them), and make zero changes to source code or program behavior.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of file paths, CLI commands, options, and exit codes in the source code are accurately documented in both English and Persian guides.
- **SC-002**: 100% of internal links and language switcher links resolve to existing files in the repository.
- **SC-003**: Root `README.md` and `README.fa.md` are concise enough to read in ~2 minutes (under ~120 lines / ~500 words).
- **SC-004**: Zero source code files are modified during the documentation update.

## Assumptions

- Existing `LICENSE` (MIT) and repository URL (`https://raw.githubusercontent.com/um-ellie/dnsctl/main`) remain as currently present in the repo.
- Detailed documentation continues to live in `docs/linux.md`, `docs/linux.fa.md`, `docs/windows.md`, and `docs/windows.fa.md`.
