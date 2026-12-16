# Feature Specification: Architecture & Reliability Fixes

**Feature Branch**: `009-architecture-reliability-fixes`  
**Created**: 2026-12-16  
**Status**: Draft  
**Input**: User description: "Approve and fix everything from the architecture review while keeping dns-set (saving user's personal DNS) separate from dns-on (enabling previously saved DNS)."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Separate Custom DNS Configuration and Activation with Safe Rollback (Priority: P1)

A user configures their personal DNS server address(es) or a built-in preset using `dns-set` and later enables it using `dns-on`. `dns-set` validates and saves the configuration (and updates active DNS only if custom DNS is already on), while `dns-on` solely activates the previously saved configuration. If saving the configuration is interrupted or fails after updating active DNS, the system automatically restores the previous DNS state.

**Why this priority**: Setting a user's custom DNS is the core purpose of the tool, and keeping configuration separate from activation preserves predictable behavior while closing a rollback gap on interruption.

**Independent Test**: Run `dns-set` with a custom IP while `dnsctl` is off and verify it saves without activating; run `dns-on` and verify it activates the saved IP; simulate a failure or signal during config write while active and verify the previous DNS is restored.

**Acceptance Scenarios**:

1. **Given** custom DNS is off, **When** the user runs `dns-set` with valid personal DNS server address(es), **Then** the addresses are validated and saved, and custom DNS remains off until `dns-on` is run.
2. **Given** custom DNS addresses were saved via `dns-set`, **When** the user runs `dns-on`, **Then** custom DNS is enabled using the saved configuration; `dns-on` rejects inline server/preset arguments.
3. **Given** custom DNS is already on, **When** the user runs `dns-set` with new valid addresses and an interruption or write failure occurs while saving the configuration, **Then** the active DNS is rolled back to its prior state.

---

### User Story 2 - Accurate Resolver Verification and Fast Status Checks (Priority: P1)

When enabling or updating custom DNS, the system verifies name resolution through the actual system resolver path rather than bypassing it. When checking status, the lookup probe completes within 1 second even when offline or when DNS is unreachable.

**Why this priority**: Bypassing the system resolver during verification can mask broken DNS wiring, and slow status checks degrade everyday usability when offline.

**Independent Test**: Simulate a broken system resolver configuration while upstream is reachable and verify activation fails and rolls back; run status check when DNS is unreachable and verify it completes in under 1.5 seconds.

**Acceptance Scenarios**:

1. **Given** custom DNS is applied to a DNS manager whose system resolver wiring is broken, **When** verification runs, **Then** the lookup fails and the system rolls back to the previous DNS state.
2. **Given** the machine is offline or DNS is unreachable, **When** the user runs `dns-status`, **Then** the command reports `Lookup : failed` and completes within 1 second for the lookup check.
3. **Given** the user wants an instant status check without any network probe, **When** the user passes `--fast` to `dns-status`, **Then** the lookup probe is skipped.

---

### User Story 3 - Reliable Network Interface Switching Across Platforms (Priority: P2)

When a user switches active network connections (such as from wired Ethernet to Wi-Fi) while custom DNS is active, updating or re-applying DNS cleanly reverts the previous interface and applies custom DNS to the new active interface. If applying to the new interface fails on Windows after reverting the old one, active state is cleared so status accurately reflects `off`.

**Why this priority**: Laptop users frequently switch between wired and wireless interfaces; stale interface tracking leaves DNS misconfigured or status reporting inaccurate.

**Independent Test**: Simulate an active custom DNS session on one interface, change the default-route interface to a second interface, run `dns-set` or `dns-on`, and verify the old interface is reverted and the new interface receives the custom DNS; on failure of the new interface, verify status reports `off`.

**Acceptance Scenarios**:

1. **Given** custom DNS is active on interface A and the default route moves to interface B, **When** the user updates or re-enables custom DNS, **Then** interface A is restored and custom DNS is applied to interface B.
2. **Given** custom DNS was active on interface A, interface A was reverted during a switch to interface B, and applying to interface B fails, **When** rollback completes, **Then** persisted active state is cleared and `dns-status` reports `off`.

---

### User Story 4 - Consolidated Backend Handling, Presets, and CLI Option Parsing (Priority: P3)

Linux DNS manager operations are consolidated behind a single backend interface without duplicating state paths in the uninstaller, and built-in presets and common CLI flags are defined in one place across each platform script.

**Why this priority**: Reduces code complexity and prevents configuration/path drift when maintaining backends or adding presets.

**Independent Test**: Verify all existing backend selection, status, apply, remove, preset listing, help output, and uninstall tests pass without behavioral regression.

**Acceptance Scenarios**:

1. **Given** a user runs `dnsctl presets` or views help text, **When** presets are listed, **Then** they match the single canonical preset definition.
2. **Given** a user runs the uninstaller after using any supported Linux DNS manager, **When** uninstallation completes, **Then** custom DNS is disabled and all runtime/configuration files are removed.

---

### Edge Cases

- What happens when `dns-set` is invoked with no arguments? It exits with the missing-arguments error code without modifying saved configuration or active DNS.
- What happens when `dns-on` is invoked with unexpected positional arguments (such as an IP address)? It exits with a usage error reminding the user to use `dns-set` first.
- What happens when `dns-status` is run with `--fast`? It reports state, active servers, saved servers, and manager immediately, with lookup reported as skipped (or `skipped`).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `dns-set` MUST validate and save the user's custom DNS server address(es) or built-in preset, and MUST NOT activate custom DNS when it is currently off.
- **FR-002**: `dns-on` MUST only enable custom DNS using the previously saved configuration (or the default preset if none is saved) and MUST reject server/preset arguments.
- **FR-003**: When custom DNS is already active and `dns-set` updates the servers, rollback protection MUST remain armed until the configuration file write completes successfully.
- **FR-004**: Lookup verification during `dns-on` and `dns-set` MUST test resolution through the active system resolver rather than querying an upstream server IP directly.
- **FR-005**: `dns-status` MUST cap its DNS lookup probe timeout at 1 second and MUST support a `--fast` option to skip the lookup probe.
- **FR-006**: When the active default-route network interface changes while custom DNS is active, applying or updating DNS MUST revert the prior interface and apply DNS to the new active interface.
- **FR-007**: On Windows, if the prior interface is reverted during an adapter switch and applying to the new interface fails, persisted active state MUST be cleared so `dns-status` reports `off`.
- **FR-008**: Linux DNS manager operations (`status`, `active servers`, `apply`, `remove`) MUST be consolidated behind a single backend dispatch structure, and uninstallation MUST not duplicate state file paths independently of the tool.
- **FR-009**: Built-in presets and common CLI flags (`--no-verify`, `-h`, `--help`) MUST be driven from a single source of truth per platform script.

### Key Entities *(include if feature involves data)*

- **Saved DNS Configuration**: Persisted list of user-specified or preset DNS server addresses used by `dns-on`.
- **Active DNS State**: Runtime record of whether custom DNS is enabled, which network interface/manager holds it, and the prior DNS settings needed for exact rollback.
- **DNS Preset**: Named pair of DNS server addresses defined in one canonical catalog.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `dns-set` and `dns-on` remain strictly separated across 100% of test scenarios, with `dns-set` never activating DNS from an `off` state.
- **SC-002**: `dns-status` completes in under 1.5 seconds even when the network is offline or DNS is unreachable (and instantaneously with `--fast`).
- **SC-003**: Broken system resolver wiring is caught 100% of the time during `dns-on` / `dns-set` verification and triggers automatic rollback.
- **SC-004**: All existing automated tests pass after refactoring with zero regressions, plus new tests covering signal-safe `dns-set` rollback, resolver verification, fast `dns-status`, and interface-switch state consistency.

## Assumptions

- `dns-set` receives the user's personal DNS server address(es) via CLI arguments (e.g., `dns-set 1.1.1.1`) rather than blocking for interactive stdin input, preserving scriptability and non-interactive test compatibility.
- The tool remains a zero-dependency Bash script on Linux and PowerShell script on Windows 11.
