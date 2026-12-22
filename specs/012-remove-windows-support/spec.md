# Feature Specification: Remove Windows Support (Linux-Only)

**Feature Branch**: `012-remove-windows-support`

**Created**: 2026-12-22

**Status**: Draft

**Input**: User description: "لطفا بخش windows این برنامه را به صورت کامل در همه بخش های آن پاک کنید و این برنامه فقط باید در لینوکس کار کند."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Complete Removal of Windows Artifacts and Entry Points (Priority: P1)

As a maintainer or user inspecting the repository, all Windows-specific application files, installers, uninstallers, command wrappers, tests, and platform guides are completely removed so there is no dead code, unused platform tooling, or misleading Windows artifacts anywhere in the project.

**Why this priority**: Leaving any Windows scripts, tests, or guides behind creates confusion, increases maintenance burden, and contradicts the decision to make the application Linux-only.

**Independent Test**: Inspect the repository file tree and search across all project-owned source, installer, test, and documentation files to confirm zero Windows-specific files remain and no Windows references remain in active program components.

**Acceptance Scenarios**:

1. **Given** the repository after this change, **When** a user or maintainer browses the project directory tree, **Then** no Windows application directory, Windows installers, Windows uninstallers, Windows command wrappers, Windows test suites, or Windows documentation guides exist.
2. **Given** a user searches all active project files (installers, application code, tests, root README files, and Linux guides), **When** searching for Windows platform terms, **Then** zero active references to Windows support, Windows commands, or Windows tooling remain.
3. **Given** an existing user looks for Windows installation or uninstallation instructions, **When** they open the project documentation, **Then** the repository clearly indicates that Linux is the only supported operating system.

---

### User Story 2 - Linux-Only Installer Enforcement (Priority: P1)

As a user running the top-level installer, the installer works seamlessly on Linux (both from a local clone and via remote installation) and explicitly rejects every non-Linux operating system with a clear, Linux-only error message and a non-zero exit status.

**Why this priority**: The top-level installer is the primary entry point for users; it must stop presenting Windows execution paths and enforce the Linux-only policy consistently.

**Independent Test**: Run the top-level installer on Linux (local clone mode) to confirm it delegates cleanly to the Linux installer, and simulate non-Linux operating system environments (including Windows-like environments and other unsupported systems) to confirm immediate refusal with a clear error message and non-zero exit status.

**Acceptance Scenarios**:

1. **Given** a user on Linux runs the top-level installer from a local repository clone, **When** the installer detects Linux, **Then** it proceeds directly with Linux installation without any Windows logic or dual-platform compatibility layers.
2. **Given** a user on Linux runs the top-level installer remotely, **When** the installer detects Linux, **Then** it fetches and runs the Linux installer and cleans up temporary download files on exit.
3. **Given** a user runs the top-level installer on a Windows-like environment or any other non-Linux operating system (such as macOS or BSD), **When** the operating system check runs, **Then** the installer does not attempt any Windows fallback, prints a clear message stating that only Linux is supported along with the detected OS name, and exits with a failure status.
4. **Given** a user inspects the top-level installer file, **When** reading from the first line onward, **Then** it is a single-purpose Linux installer with no embedded Windows batch preamble or Windows-compatible launcher header.

---

### User Story 3 - Linux-Only Bilingual Documentation (Priority: P2)

As a new user reading either the English or Persian documentation, every page describes a focused, Linux-only tool with accurate platform badges, feature summaries, requirements, installation steps, uninstallation steps, and detailed Linux guide links—without any leftover Windows or cross-platform wording.

**Why this priority**: Accurate documentation prevents users from attempting unsupported installations and keeps the bilingual English/Persian experience consistent and trustworthy.

**Independent Test**: Read both the English and Persian root READMEs and both English and Persian Linux detailed guides side by side, checking every section, link, badge, and platform claim for consistency and absence of Windows or cross-platform statements.

**Acceptance Scenarios**:

1. **Given** a user reads the English or Persian root README, **When** reviewing the description, platform badge, key features, requirements, quick install, uninstall, and detailed documentation links, **Then** all sections describe Linux only and contain zero Windows instructions, Windows badges, Windows prerequisites, or links to removed Windows guides.
2. **Given** a user reads the English or Persian Linux detailed guide, **When** reviewing the component descriptions (especially the top-level installer), **Then** the installer is described as a Linux-only installer rather than a cross-platform or dual-format launcher.
3. **Given** a user follows every internal documentation link in the remaining English and Persian documents, **When** resolving each link target, **Then** every link points to an existing file and there are zero broken links to removed Windows documentation.

---

### User Story 4 - Unchanged Linux Behavior & Reliability (Priority: P2)

As an existing Linux user, installing, configuring, enabling, checking status, disabling, and uninstalling the tool behave identically to before, with no regressions in DNS switching, verification, rollback, concurrency protection, or existing Linux directory paths.

**Why this priority**: Removing an unsupported platform must never break or disrupt the remaining supported platform or force existing Linux users to change their workflows.

**Independent Test**: Run the full Linux automated test suite and verify all existing tests pass without modification to core Linux DNS behavior, plus verify the Linux-only installer behavior on Linux and simulated non-Linux environments.

**Acceptance Scenarios**:

1. **Given** a Linux user follows any existing Linux installation or uninstallation instruction, **When** they run the documented commands, **Then** all Linux paths and workflows continue to operate identically to before.
2. **Given** the complete Linux test suite is executed after removing Windows support, **When** all test cases run, **Then** every test passes with no regressions.
3. **Given** a Linux user checks the tool's supported behaviors (preset listing, setting servers, enabling, disabling, status reporting, lookup verification, rollback on failure, and uninstallation), **When** compared against pre-change behavior, **Then** all behaviors remain unchanged.

---

### Edge Cases

- Running the top-level installer inside a Windows-like Unix compatibility environment (where an OS identifier reports Windows-based shell environments) must be rejected with the unsupported-OS error rather than invoking any Windows installer or falling through silently.
- Running the top-level installer on other non-Linux operating systems (e.g., macOS, FreeBSD, unknown OS identifier) must print a clear Linux-only unsupported-OS message and exit non-zero without downloading or modifying any files.
- Running the top-level installer via direct piping (without a local script file present) on Linux must continue to work cleanly without relying on any Windows header lines at the start of the file.
- Existing documentation links in both English and Persian READMEs must not leave dangling links, empty bullet lines, or broken formatting where Windows entries were removed.
- Any developer or user scanning the repository for remaining references to Windows must not confuse third-party project scaffolding files (outside the application itself) with active application Windows support.
- Previously authored historical specifications in the repository archive remain separate from the active program and are not treated as active application support.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The repository MUST completely remove all Windows-specific application files, including the Windows command implementation, installer, uninstaller, command wrappers, and automated test suite.
- **FR-002**: The repository MUST completely remove all Windows-specific documentation guides in both English and Persian.
- **FR-003**: The top-level installer MUST contain no Windows command preamble, no Windows operating system branch, and no Windows download or execution logic.
- **FR-004**: The top-level installer MUST begin cleanly as a standard Linux installer and operate solely for Linux environments (both from a local clone and when executed remotely).
- **FR-005**: When invoked on any non-Linux operating system (including Windows-based shell environments, macOS, BSD, or unrecognized systems), the top-level installer MUST abort without downloading or modifying anything, emit a clear error message to standard error stating that only Linux is supported (including the detected OS identifier), and exit with a non-zero status code.
- **FR-006**: The English and Persian root README files MUST remove all Windows mentions from summaries, platform badges, feature descriptions, prerequisites, remote and local installation sections, uninstallation sections, and detailed documentation links, clearly stating Linux-only support.
- **FR-007**: The English and Persian Linux detailed guides MUST remove any wording that describes the top-level installer or product as cross-platform or multi-format, accurately describing it as a Linux-only installer.
- **FR-008**: All internal links across the remaining documentation files MUST resolve to existing files, with zero broken links to removed Windows guides.
- **FR-009**: The English and Persian documentation MUST maintain identical facts, structural parity, and correct directional rendering (right-to-left Persian prose with left-to-right commands, paths, and code blocks).
- **FR-010**: All Linux application behavior, installation paths, uninstallation behavior, CLI commands, flags, exit codes, and safety guarantees MUST remain unchanged, with zero regressions.
- **FR-011**: Automated verification MUST confirm that the full Linux test suite passes and that the top-level installer properly handles Linux and rejects non-Linux operating systems.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Zero Windows-specific application files, installers, uninstallers, wrappers, tests, or platform guides remain in the repository.
- **SC-002**: Zero active references to Windows support, Windows tooling, or cross-platform support remain in the top-level installer, Linux application files, root README files (English and Persian), or Linux guides (English and Persian).
- **SC-003**: 100% of remaining internal documentation links resolve to valid files in the repository with zero broken links.
- **SC-004**: Invoking the top-level installer on any simulated non-Linux operating system (at least Windows-compatible shell environments, macOS, and an unknown OS) exits with a non-zero status code 100% of the time and clearly communicates Linux-only support without performing any downloads or file changes.
- **SC-005**: 100% of existing Linux automated tests pass without altering any Linux DNS switching, verification, rollback, or uninstall behavior.
- **SC-006**: English and Persian root READMEs and Linux guides accurately and consistently reflect Linux-only support with no formatting errors or dangling empty sections.

## Assumptions

- **Existing Linux layout preserved**: All Linux source files, installer, uninstaller, and tests remain at their current Linux directory paths so existing local and remote installation commands continue to work without breaking changes.
- **Historical specifications preserved**: Past feature specifications stored in the repository's specification history directory are treated as historical records rather than active program components and will not be deleted or rewritten. In particular, the draft Windows redesign specification (`011-redesign-windows-dnsctl`) is superseded by this Linux-only decision.
- **Workflow scaffolding untouched**: Project workflow automation tooling files that exist solely for repository management (and are not part of the DNS switcher application) are out of scope for this removal.
- **No migration or Windows cleanup tool required**: Users previously running the tool on Windows can manually use standard OS settings or prior releases if needed; this change does not provide a new Windows uninstaller or migration tool because Windows support is being completely removed.
- **Remote URL compatibility**: Existing Linux installation paths referenced by remote users remain intact so published Linux install commands continue working immediately once merged.
- **No changes to `.gitignore` unless Windows-specific**: Generic OS ignore rules (such as common desktop metadata files) are harmless developer conveniences and do not represent Windows support in the application; they remain unchanged unless desired otherwise.
