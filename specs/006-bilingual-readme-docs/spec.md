# Feature Specification: Bilingual English and Persian Documentation Suite

**Feature Branch**: `006-bilingual-readme-docs`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Rewrite and reorganize all README documentation of this project into a professional, clean, modern, bilingual (English and Persian) documentation set with separate README.md and README.fa.md files, concise root landing page, and detailed component/system-impact docs derived strictly from source code."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Concise Bilingual GitHub Landing Page (Priority: P1)

As a prospective user visiting the repository in either English or Persian, I want a short, modern, scannable root landing page in my preferred language with a top-level language switcher so I can understand what `dnsctl` does, verify requirements, install it, run basic commands, uninstall it, and navigate to detailed documentation in about two minutes.

**Why this priority**: The root README is the first impression of the project; keeping it concise and cleanly separated by language prevents scrolling through mixed-direction walls of text.

**Independent Test**: Can be verified by opening `README.md` and `README.fa.md`, confirming each takes roughly two minutes to read, testing the top language switcher links between them, and verifying all required sections and links to detailed documentation are present.

**Acceptance Scenarios**:

1. **Given** a user opens the root `README.md`, **When** they read from top to bottom, **Then** they see a top language switcher linking to `README.fa.md`, the project name, a one-line description, key features, requirements, quick install, basic usage, uninstallation, and links to detailed documentation.
2. **Given** a Persian-speaking user clicks the language switcher to open `README.fa.md`, **When** they read it on GitHub, **Then** all prose renders naturally in fluent right-to-left Persian while all commands, file paths, and code blocks remain in English and left-to-right.
3. **Given** both `README.md` and `README.fa.md`, **When** comparing their structure and information, **Then** both files mirror each other section-for-section with identical technical facts.

---

### User Story 2 - Complete, Code-Verified Detailed Documentation (Priority: P2)

As a security-conscious user or system administrator evaluating `dnsctl` before running it, I want detailed component documentation (in English and Persian) that transparently explains every command, script, file touched, OS setting modified, privilege requirement, persistence/rollback behavior, and troubleshooting path based strictly on the actual code.

**Why this priority**: Users granting root/administrator privileges to a network-modifying tool need exact, verifiable transparency about what the tool creates, reads, modifies, or deletes on their system.

**Independent Test**: Can be verified by cross-checking every documented file path, command, option, exit code, OS change, persistence rule, and troubleshooting scenario against the repository's actual scripts and confirming zero discrepancies or invented behaviors.

**Acceptance Scenarios**:

1. **Given** a user reads the detailed documentation for Linux or Windows, **When** they inspect the file/directory impact table, **Then** every file and directory created, read, modified, or deleted by the tool and its installers/uninstallers is listed with its exact path, purpose, and lifecycle trigger.
2. **Given** a user wants to know what changes persist across reboots or require elevated privileges, **When** they read the OS impact and rollback sections, **Then** the documentation clearly states which actions require root/administrator privileges, which changes persist after reboot, which are backed up, how each is reverted, and any case that cannot be reverted automatically.
3. **Given** a user encounters an error exit code or failure mode, **When** they consult the troubleshooting section, **Then** every documented failure mode corresponds to an actual error path in the codebase with accurate recovery steps.

---

### User Story 3 - Code-Accurate Documentation Without Code Changes (Priority: P3)

As a project maintainer, I want the documentation rewrite to derive strictly from the source code without modifying any program behavior, while surfacing any bugs or existing-doc mismatches discovered during the audit.

**Why this priority**: Ensures documentation never drifts from reality and prevents undocumented side effects or silent code edits during a documentation-only effort.

**Independent Test**: Can be verified by confirming `git diff` touches only documentation files, and that any discovered bugs or old-README contradictions are explicitly reported rather than silently fixed or copied.

**Acceptance Scenarios**:

1. **Given** the documentation rewrite is complete, **When** reviewing repository changes, **Then** zero source code, installer, or test files have been modified.
2. **Given** an existing README statement contradicts the actual code, **When** the documentation is updated, **Then** the new documentation reflects what the code actually does and the mismatch is reported to the maintainer.

---

### Edge Cases

- What happens when no license file exists in the repository? The root README omits a fabricated license claim (or notes that no license file is present) rather than inventing one.
- What happens when a detail cannot be verified solely from reading the source code? It is flagged to the maintainer for confirmation rather than guessed.
- What happens with RTL/LTR rendering on GitHub Markdown? Persian prose uses proper RTL wrapping where needed while fenced code blocks, inline code paths, and CLI commands remain strictly LTR and in English.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Documentation MUST be provided as separate mirrored English (`README.md`) and Persian (`README.fa.md`) files at the root and for every detailed documentation file.
- **FR-002**: Every documentation file MUST include a top-of-file language switcher link pointing directly to its counterpart in the other language.
- **FR-003**: English and Persian counterparts MUST share the same section structure and convey identical technical information, with fluent, natural Persian prose and English-only commands, paths, and code comments.
- **FR-004**: Root `README.md` and `README.fa.md` MUST remain concise (~2-minute read) and include only: project name, one-line description, key features, requirements, quick install, basic usage, uninstall instructions, links to detailed docs, license (only if present in the repo), and sparing, accurate badges if useful.
- **FR-005**: Detailed documentation (placed in `docs/` or alongside `linux/` and `windows/` components) MUST cover step-by-step behavior of every command, script, and component, plus installation, configuration, usage, updating, and uninstallation.
- **FR-006**: Detailed documentation MUST include a structured table of every file and directory created, read, modified, or deleted (full path, purpose, and when it happens).
- **FR-007**: Detailed documentation MUST document every OS-level change (packages/tools used, services, network/system settings, permissions, environment/PATH changes, and root/administrator requirements).
- **FR-008**: Detailed documentation MUST specify reboot persistence, backup/snapshot behavior, and exact reversion steps for every change (explicitly noting anything not automatically reverted).
- **FR-009**: Detailed documentation MUST include troubleshooting guidance strictly for failure cases and exit codes actually produced by the codebase.
- **FR-010**: All documentation content MUST be derived strictly from the repository's actual source code; no source code or program behavior may be modified, and any bugs or old-doc mismatches found MUST be reported to the user.

### Key Entities *(include if feature involves data)*

- **Root Landing README (`README.md`, `README.fa.md`)**: Concise entry-point documentation with language switcher and navigation to detailed docs.
- **Detailed Component / System Guides**: Paired English and Persian (`*.md` and `*.fa.md`) technical references covering Linux, Windows, unified installer, file-impact tables, OS changes, persistence/reversion, and troubleshooting.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of files, directories, commands, flags, environment variables, exit codes, and OS changes present in the codebase are accurately documented in both English and Persian.
- **SC-002**: 100% of internal links and bilingual language switchers resolve to valid counterpart files with matching structure.
- **SC-003**: Root `README.md` and `README.fa.md` can each be read in approximately 2 minutes (~300–500 words).
- **SC-004**: Zero source code, installer, or test files are modified during execution of this specification.

## Assumptions

- No `LICENSE` file currently exists in the repository root, so the root README will not invent a license and will note/omit it accurately.
- Placing detailed documentation under `docs/` (e.g., `docs/linux.md` + `docs/linux.fa.md`, `docs/windows.md` + `docs/windows.fa.md`, or `docs/architecture-and-system-impact.md`) keeps the repository root and component folders clean while linking cleanly from the root README.
- All code blocks, CLI commands, and code comments inside documentation will remain in English and LTR even in `*.fa.md` files.
