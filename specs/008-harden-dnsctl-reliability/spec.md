# Feature Specification: Harden dnsctl Reliability and Status UX

**Feature Branch**: `008-harden-dnsctl-reliability`  
**Created**: 2026-12-16  
**Status**: Draft  
**Input**: User description: "Architecture review findings 1-5 for dnsctl reliability, rollback safety, fast status checks, installer/uninstaller hardening, and strict separation where dns-set only saves new DNS and dns-on always activates DNS."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Safe Rollback and Adapter Tracking During DNS Updates (Priority: P1)

When a user updates custom DNS settings or activates custom DNS on Linux or Windows, any failure midway through the operation leaves the system in a clean, consistent state rather than partially modified. Additionally, if the user switches active network connections (for example, from Wi-Fi to Ethernet) while custom DNS is active on Windows, updating or re-applying DNS restores the previous adapter and applies custom DNS to the current active adapter.

**Why this priority**: Partial failures and stale adapter state can break a user's internet connectivity or leave orphaned DNS overrides that are difficult to recover from manually.

**Independent Test**: Simulate a configuration write failure during `dns-set` (while active) and a state-file write failure during `systemd-resolved` activation, then verify that adapter/interface DNS settings and active state are fully reverted. Also simulate switching the default-route adapter while custom DNS is active on Windows and verify the old adapter is restored and the new one is configured.

**Acceptance Scenarios**:

1. **Given** custom DNS is active on Windows and the user runs `dns-set` with a valid new DNS server, **When** saving the updated configuration fails after the adapter DNS was modified, **Then** the adapter DNS and active state are rolled back to their previous values and the command exits with an error.
2. **Given** custom DNS is active on Windows on Adapter A and the user switches the default network route to Adapter B, **When** custom DNS is re-applied or updated, **Then** Adapter A is restored to its pre-`dnsctl` DNS configuration and custom DNS is applied to Adapter B.
3. **Given** custom DNS is being activated on a Linux system using `systemd-resolved`, **When** persisting the active state file fails after the interface DNS is modified, **Then** rollback still reverts the interface's DNS settings so no orphaned override remains.

---

### User Story 2 - Fast Status Checks and Saved DNS Visibility (Priority: P2)

When a user checks DNS status with `dns-status`, the command responds promptly even when offline or when DNS resolution is broken, and clearly shows the saved custom DNS configuration alongside the current active state.

**Why this priority**: `dns-status` is the primary diagnostic command. Multi-second retry delays on Windows degrade everyday usability, and hiding the saved configuration when custom DNS is off forces users to inspect config files manually.

**Independent Test**: Run `dns-status` on Windows with unreachable DNS or offline network and verify it completes after a single lookup attempt without retry delays. Run `dns-status` when custom DNS is off and verify the saved custom DNS servers are visible.

**Acceptance Scenarios**:

1. **Given** a Windows host where DNS resolution fails or times out, **When** the user runs `dns-status`, **Then** only a single DNS lookup attempt is made without retry sleep delays.
2. **Given** custom DNS is currently off and custom DNS servers are saved in configuration, **When** the user runs `dns-status`, **Then** the output displays the saved custom DNS servers so the user knows what `dns-on` will activate.
3. **Given** custom DNS is currently off and the user runs `dns-set <servers>`, **When** the command completes, **Then** it only saves the new DNS configuration without activating custom DNS, and `dns-on` remains the dedicated command for activating DNS.

---

### User Story 3 - Hardened Installers, Uninstallers, and Windows Elevation (Priority: P3)

Installing, uninstalling, and running elevated DNS commands work reliably across edge cases such as paths containing special characters, non-standard exit conditions, and incomplete cleanup states.

**Why this priority**: Hardening installation, uninstallation, and privilege elevation prevents silent leftover system configuration and fragile failures on non-default user paths.

**Independent Test**: Run the Linux uninstaller when `dns-off` fails or is non-executable and verify leftover NetworkManager override files are removed. Run Windows installer wrapper generation and elevated execution with paths containing single quotes and missing/non-numeric exit codes.

**Acceptance Scenarios**:

1. **Given** a Linux system with a leftover `dnsctl` NetworkManager configuration file, **When** the uninstaller runs and `dns-off` fails or is not executable, **Then** the uninstaller still removes `/etc/NetworkManager/conf.d/99-dnsctl.conf`.
2. **Given** a Windows installation path or temporary directory containing special characters such as single quotes, **When** an elevated `dnsctl` command runs, **Then** arguments and output/exit-code file paths are safely handled and missing or non-numeric exit codes produce a clear failure rather than crashing.
3. **Given** the Windows installer creates command wrappers (`dns-on`, `dns-off`, `dns-set`, `dns-status`), **When** wrappers are generated, **Then** each wrapper invokes `dnsctl` reliably without depending on fragile regex text replacement of `dnsctl.cmd`.

---

### Edge Cases

- What happens when `dns-set` is run while custom DNS is `off`? It MUST only validate and save the new DNS servers to configuration and MUST NOT activate custom DNS.
- What happens when `dns-on` is run? It MUST always activate the saved custom DNS servers (per the strict separation between `dns-set` and `dns-on`).
- What happens when an IPv4 address with leading zeros (e.g., `01.1.1.1`) or an invalid IPv6 address is passed to `dns-set`? Both Linux and Windows MUST reject it consistently with a validation error.
- What happens during Windows elevation if the elevated child process terminates abnormally before writing its exit code file? The caller MUST handle the missing or non-numeric exit code gracefully and report an error.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `dns-set` MUST solely validate and save the new DNS servers to configuration when custom DNS is off, and MUST NOT activate custom DNS.
- **FR-002**: `dns-on` MUST remain the command responsible for activating the saved custom DNS servers.
- **FR-003**: On Windows, if saving the configuration file fails during `dns-set` while custom DNS is active, the system MUST roll back both the adapter DNS changes and the active state file to their prior state.
- **FR-004**: On Windows, when custom DNS is active and the active default-route network adapter changes, applying or updating custom DNS MUST restore the previously modified adapter before applying custom DNS to the new active adapter.
- **FR-005**: On Linux `systemd-resolved`, if persisting the active state fails during activation or update, rollback MUST still revert the network interface's DNS settings even if the state file was not yet written.
- **FR-006**: On Windows, `dns-status` MUST execute at most one DNS lookup attempt without retry sleep delays.
- **FR-007**: `dns-status` MUST display the currently saved custom DNS servers from configuration alongside the current status.
- **FR-008**: IPv4 and IPv6 address validation on both Linux and Windows MUST strictly reject invalid addresses (including IPv4 octets with leading zeros) using clear, maintainable validation logic.
- **FR-009**: On Linux, backend state reading and key-value parsing MUST avoid redundant global caching and duplicated parsing logic while preserving all existing external behavior.
- **FR-010**: On Windows, installer wrapper generation (`dns-on`, `dns-off`, `dns-set`, `dns-status`) MUST generate clean wrapper scripts directly without fragile regex replacement of `dnsctl.cmd`.
- **FR-011**: On Linux, the uninstaller MUST remove `/etc/NetworkManager/conf.d/99-dnsctl.conf` if present, even if `dns-off` fails or is not executable.
- **FR-012**: On Windows, elevated command execution MUST safely quote/escape file paths containing special characters (such as single quotes) and safely parse exit code files without assuming a valid integer is always present.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of simulated rollback failure scenarios (Windows config write failure and Linux `systemd-resolved` state write failure) leave zero orphaned DNS overrides on the system.
- **SC-002**: Windows `dns-status` completes DNS health checks in a single lookup attempt without artificial retry sleep delays (eliminating the ~700ms+ retry overhead when DNS is failing).
- **SC-003**: `dns-set` never activates custom DNS when custom DNS is off, and `dns-on` always activates the saved custom DNS configuration.
- **SC-004**: All existing automated tests continue to pass alongside new tests covering rollback, adapter switching, single-attempt status checks, strict IP validation, and uninstaller cleanup.

## Assumptions

- `dns-set` continues to update the active DNS if custom DNS is already `on` (with full rollback on config-write failure), while never activating custom DNS when it is `off`.
- `dns-on` continues to activate the saved custom DNS configuration without requiring arguments.
- Existing configuration file formats (`dnsctl.conf` on Linux, `config.json` on Windows) and state file formats remain backwards-compatible.
