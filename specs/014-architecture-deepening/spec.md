# Feature Specification: Architecture Deepening and Consistency Improvements

**Feature Branch**: `014-architecture-deepening`

**Created**: 2026-12-28

**Status**: Draft

**Input**: User description: "Fix all architectural improvement items identified in the architecture review step by step in the best way: (1) unify duplicated uninstall logic and artifact inventory, (2) collapse shallow backend dispatchers and eliminate backend-type leakage including lookup verification consistency, (3) deepen DNS mutation transaction flow covering elevation, locking, and signal-safe rollback, (4) improve mock-root test harness and close untested failure seams, and (5) evaluate root install/uninstall launchers without unnecessary coupling."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Identical, Drift-Free Uninstall Behavior Across Entry Points (Priority: P1)

A user or maintainer runs either the built-in CLI uninstall command or the standalone uninstaller (including when the installed CLI binary is missing or broken). Both entry points revert the exact same set of active and legacy DNS overrides, remove the exact same set of managed, legacy, and leftover temporary files, preserve unrelated files in the user's configuration directory, perform the exact same post-uninstall verification, and report identical failure and manual recovery guidance when anything remains.

**Why this priority**: Uninstall logic is currently maintained in two separate, nearly identical copies and the legacy artifact list is repeated in a third place during installation. Any future addition or removal of a managed or legacy file risks leaving behind silent residue or failing to warn users consistently.

**Independent Test**: Run both the CLI uninstall command and the standalone uninstaller against identical mock environments containing active overrides, legacy overrides, leftover temporary files, and unrelated user files; confirm identical files are removed, identical items are preserved, dry-run previews match, and failure reports match when reversion is blocked.

**Acceptance Scenarios**:

1. **Given** a system with active overrides, legacy overrides, leftover temporary files, and an unrelated file in the user configuration directory, **When** uninstall is executed via the CLI command or the standalone uninstaller, **Then** both remove the exact same managed and legacy artifacts, revert the exact same overrides, preserve the unrelated file, and report verified completion.
2. **Given** the installed CLI binary is missing or non-functional, **When** the standalone uninstaller runs, **Then** it still reverts all active and legacy overrides, removes remaining artifacts, and verifies completion without depending on the installed binary.
3. **Given** a dry-run preview is requested via either entry point, **When** executed, **Then** no files or DNS settings are modified and both report the exact same planned removals and reversions.
4. **Given** an override cannot be reverted or a file cannot be removed, **When** uninstall runs via either entry point, **Then** it exits with a non-zero status, lists every remaining item, and provides clear manual recovery commands without claiming success.
5. **Given** legacy artifacts exist during installation, **When** the installer checks for legacy files, **Then** the set of checked legacy artifacts matches the single authoritative artifact inventory used by uninstall.

---

### User Story 2 - Consistent DNS Manager Behavior and Lookup Verification (Priority: P2)

A user on Linux uses any of the three supported DNS managers (openresolv, NetworkManager, or systemd-resolved) to enable, update, inspect, or disable custom DNS. Every manager handles its own detection, active/legacy state, server reading, apply, revert, and lookup verification consistently—so status checks and activation checks agree on whether name resolution actually works for the active manager.

**Why this priority**: Today, manager-specific details leak outside the manager selection area, openresolv detection rules are duplicated across multiple places, and the status command performs lookup verification differently from the activation command on systemd-resolved.

**Independent Test**: Exercise enable, update, status, and disable for each of the three supported managers in isolation; confirm that lookup verification behavior during status matches activation for the same manager and that no manager-specific branching leaks into unrelated user flows.

**Acceptance Scenarios**:

1. **Given** any supported DNS manager is active, **When** a user enables, updates, or checks status with lookup verification enabled, **Then** the active manager's own resolution verification rules are applied consistently across both mutation and status checks.
2. **Given** openresolv is checked during normal commands, uninstall cleanup, or post-uninstall verification, **When** detection runs, **Then** a single consistent detection rule is used everywhere with no divergent results.
3. **Given** a legacy override exists for the active manager, **When** the user disables custom DNS, **Then** both current and legacy overrides are cleanly reverted in one consistent flow with clear status output.
4. **Given** a user checks status with the fast flag, **When** executed, **Then** lookup verification is skipped immediately regardless of active manager.

---

### User Story 3 - Safe, Atomic DNS Mutation Lifecycle (Priority: P2)

A user enables, disables, or updates active DNS settings—even under concurrent execution, insufficient permissions, invalid configuration files, or sudden interruption signals. Every DNS-mutating operation follows the same invariant sequence: preserve the invoking user's home directory across privilege elevation, acquire exclusive access before inspecting mutable state, snapshot prior DNS state, arm automatic rollback, apply and verify changes, persist configuration atomically (when updating), and guarantee rollback is disarmed only after full completion.

**Why this priority**: Currently each mutating command sequences privilege elevation, locking, path re-initialization, and rollback flags differently—increasing the risk of subtle ordering bugs, double rollbacks, or missed cleanup when an error or signal occurs.

**Independent Test**: Execute enable, disable, and active update flows across unprivileged elevation, lock contention, lookup failure, apply failure, configuration write failure, and interruption signals; verify prior DNS state is always preserved or restored and no orphaned temporary files remain.

**Acceptance Scenarios**:

1. **Given** custom DNS is active and a user updates their saved servers, **When** applying succeeds, lookup succeeds, or saving configuration fails, **Then** configuration and active DNS stay consistent (either both updated or active DNS rolled back to its prior state).
2. **Given** an interruption signal (INT, TERM, or HUP) arrives mid-mutation, **When** the command handles the signal, **Then** the prior DNS state is restored, temporary files are cleaned up, and the command exits with the signal error code.
3. **Given** another mutating DNS command is already in progress, **When** a second mutating command starts (enable, disable, or active update), **Then** it fails fast with the lock-contention error without modifying DNS or configuration.
4. **Given** a user saves servers while custom DNS is inactive, **When** the command runs, **Then** no privilege elevation or system lock is requested and the user's configuration is saved immediately.

---

### User Story 4 - Reliable, Comprehensive Verification Harness (Priority: P3)

A maintainer running the project's isolated test suite verifies every supported DNS manager individually without manual environment teardown, and receives automated verification for previously untested failure modes: interruption-signal rollback, default-interface switching on systemd-resolved, malformed or unreadable configuration files, and behavioral parity between CLI uninstall and standalone uninstall.

**Why this priority**: Good architectural improvements need trustworthy automated checks across the real user-facing command interface so regressions are caught immediately without touching the host system.

**Independent Test**: Run the full test suite on a clean Linux environment and confirm all existing checks plus the new manager-isolation, rollback, interface-switching, malformed-config, and uninstall-parity checks pass without modifying any host files.

**Acceptance Scenarios**:

1. **Given** a test selects a specific DNS manager, **When** the isolated test environment is prepared, **Then** only that manager is present without tests manually deleting other simulated managers.
2. **Given** a mutation is interrupted by a termination signal mid-flight, **When** the automated test executes that scenario, **Then** it confirms previous DNS settings are restored and exit code matches the signal category.
3. **Given** the default network interface changes between activations on systemd-resolved, **When** the automated test updates active DNS, **Then** it confirms the previous interface is reverted and the new interface is recorded.
4. **Given** the user's saved configuration file contains malformed, invalid, or partial entries, **When** status and enable commands run, **Then** invalid entries are safely ignored without crashing or applying unsafe values.
5. **Given** identical pre-uninstall fixtures, **When** both the CLI uninstall command and the standalone uninstaller run, **Then** automated assertions verify identical removal, preservation, and reporting outcomes.

---

### User Story 5 - Keep Independent Remote Launchers Minimal (Priority: P4)

A user installs or uninstalls remotely via a single-file launcher fetched over the network. Both launchers remain self-contained and independently fetchable without introducing an extra remote dependency or unnecessary coupling.

**Why this priority**: Architectural review explicitly confirmed that merging or extracting shared code from the two tiny root launchers would violate the self-contained remote-execution contract for minimal benefit.

**Independent Test**: Confirm both root launchers continue to reject non-Linux systems and succeed in simulated remote download execution with no extra remote file fetched.

**Acceptance Scenarios**:

1. **Given** a user runs the remote install or uninstall launcher on Linux, **When** executed without a local repository checkout, **Then** each launcher fetches only the files required for its own task and completes normally.
2. **Given** a user runs either launcher on a non-Linux system, **When** executed, **Then** it exits with an error stating only Linux is supported.

---

### Edge Cases

- What happens when `SUDO_USER` is set after privilege elevation and the invoking user's home path contains spaces? User home resolution must behave identically across normal commands and uninstall flows, preserving ownership and handling spaces safely.
- What happens when a user's configuration file or directory is a symlink? Symlinks must be refused and the active DNS rollback must restore prior settings if the update was active.
- What happens when the user's configuration file is malformed (missing `=`, unknown keys, quoted invalid IPs, empty `SERVERS=`)? Invalid values must be ignored cleanly so the system treats configuration as unset rather than crashing or applying invalid addresses.
- What happens when a single DNS manager is unavailable or disabled during uninstall? Uninstall must still remove its drop-in/state files, skip only the unavailable live reload with a warning, and accurately report any un-reverted active overrides.
- What happens when the CLI uninstall command removes its own executable during execution? Execution must complete its verification pass and exit cleanly with accurate status.
- What happens when a user calls a command with `--help` or `-h`? Help output must remain concise, accurate, and unchanged in contract.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST maintain a single authoritative definition of managed, legacy, and leftover temporary artifacts used consistently by installation warnings, CLI uninstall, standalone uninstall, and post-uninstall verification.
- **FR-002**: The CLI uninstall command and the standalone uninstaller MUST deliver identical reversion, removal, dry-run preview, directory preservation, verification, and failure-reporting behavior.
- **FR-003**: The standalone uninstaller MUST remain fully self-contained and capable of complete cleanup and verification even when the installed CLI executable is missing, corrupted, or unusable.
- **FR-004**: Installer legacy detection MUST check the same legacy artifact set covered by uninstall.
- **FR-005**: Each supported DNS manager (openresolv, NetworkManager, systemd-resolved) MUST encapsulate its own detection, active/legacy status check, active server inspection, override location reporting, apply, revert, legacy revert, and name-resolution verification behind a uniform manager interface.
- **FR-006**: Openresolv availability detection MUST follow a single consistent rule across normal commands, uninstall cleanup, and post-uninstall verification.
- **FR-007**: Lookup verification behavior during status checks MUST match lookup verification behavior during activation/update for the active DNS manager, while continuing to honor the fast-status skip flag.
- **FR-008**: All DNS-mutating commands (enable, disable, and updating while active) MUST execute through a single consistent mutation lifecycle covering privilege elevation, invoking-user home preservation, exclusive locking, prior-state snapshotting, automatic rollback arming/disarming, and atomic state/config persistence.
- **FR-009**: Updating DNS servers while custom DNS is inactive MUST NOT request privilege elevation or acquire the system lock.
- **FR-010**: Invoking-user home resolution MUST follow identical rules and parsing behavior across both the CLI command and the standalone uninstaller.
- **FR-011**: The existing public CLI surface (commands, flags, exit codes, output messages, environment variable overrides, and Home-first configuration rules) MUST remain backward-compatible.
- **FR-012**: The isolated test suite MUST allow configuring a single target DNS manager cleanly per test case without manual deletion of unrelated simulated managers.
- **FR-013**: The isolated test suite MUST verify interruption-signal rollback, systemd-resolved default-interface switching, malformed/partial configuration handling, and behavioral parity between CLI uninstall and standalone uninstall.
- **FR-014**: Root remote install and uninstall launchers MUST remain independently self-contained with no extra remote file dependencies.
- **FR-015**: Documentation (if any internal structure notes apply) and project files MUST remain free of unrelated temporary files or speculative abstractions.

### Key Entities

- **Artifact Inventory**: The canonical set of managed files, legacy files, lock files, state files, drop-ins, executables, and temporary-file patterns owned or cleaned up by the tool.
- **DNS Manager**: A platform-specific DNS management backend (openresolv, NetworkManager, or systemd-resolved) exposing uniform detection, state inspection, mutation, reversion, and lookup verification behaviors.
- **Mutation Transaction**: The guarded lifecycle for changing system DNS state: elevation, invoking-user path preservation, lock acquisition, prior-state snapshot, apply, verify, optional config persistence, signal-safe rollback, and cleanup.
- **Invoker Home Context**: The resolved home directory, UID, and GID of the real invoking user (preserved across privilege elevation) determining personal configuration and user-local executable paths.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Zero duplicated uninstall cleanup/verification implementations exist as independently maintained divergent copies; any artifact added or changed updates a single authoritative place.
- **SC-002**: 100% of existing automated test assertions (140/140) continue to pass with no regressions to CLI commands, exit codes, or output contracts.
- **SC-003**: Automated parity verification confirms identical outcomes between CLI uninstall and standalone uninstall across dry-run, clean removal, missing-binary/unrelated-file preservation, and partial-failure scenarios.
- **SC-004**: 100% of the newly identified test gaps (signal rollback, systemd-resolved interface switching, malformed config recovery, uninstall parity) are covered by passing automated checks executed strictly inside isolated mock environments.
- **SC-005**: Lookup verification produces identical pass/fail semantics between status checks and activation checks for every supported DNS manager.
- **SC-006**: Root remote install and uninstall launchers continue to succeed with zero additional network fetches and reject all non-Linux platforms.

## Assumptions

- Existing external CLI contract (`specs/013-dns-cli-redesign/contracts/cli-contract.md`) and installer contract (`specs/013-dns-cli-redesign/contracts/installer-contract.md`) remain authoritative and must not be broken.
- Linux-only support remains unchanged.
- Standalone distribution via `curl | bash` requires both the root launchers and the standalone uninstaller to remain executable without relying on the user's installed binary or extra runtime network fetches.
- A lightweight single-source build/sync mechanism or embedded canonical definition is acceptable during planning as long as end users receive fully self-contained executables and scripts without extra runtime dependencies.
- All automated tests continue to run strictly inside isolated temporary directories and never modify the host system's DNS settings or files.
