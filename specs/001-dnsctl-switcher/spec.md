# Feature Specification: dnsctl System DNS Switcher

**Feature Branch**: `001-dnsctl-switcher`

**Created**: 2026-11-29

**Status**: Draft

**Input**: User description: "Build "dnsctl", a tiny, fast terminal tool for Debian 13 (KDE) that lets one person switch the system-wide DNS on and off with a single short command, and restore the original behavior at any time without side effects."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Toggle Custom System DNS On and Off (Priority: P1)

A single power-user wants to switch their Debian 13 (KDE) machine from its default router/DHCP DNS to a preferred custom DNS and later return to the exact original DNS behavior using two short terminal commands (`dns-on` and `dns-off`). After switching, the tool verifies that name resolution still works; if the check fails, it automatically restores the previous DNS configuration and informs the user.

**Why this priority**: Rapidly enabling custom DNS and cleanly restoring the original system DNS without leftover side effects is the core purpose of the tool.

**Independent Test**: Run `dns-on` when custom DNS servers are configured, verify system-wide DNS uses the custom servers and lookup succeeds, then run `dns-off` and verify the system returns to its original DHCP/router DNS state.

**Acceptance Scenarios**:

1. **Given** the system is using default DHCP/router DNS and valid custom DNS servers are saved, **When** the user runs `dns-on`, **Then** custom DNS becomes active system-wide, a quick lookup check passes, and a concise confirmation message is shown.
2. **Given** custom DNS is active, **When** the user runs `dns-off`, **Then** the custom DNS override is removed, the system returns to its original DNS behavior, and a concise confirmation message is shown.
3. **Given** custom DNS is already off (or `dns-on` was never run), **When** the user runs `dns-off`, **Then** the command completes safely without error or side effects and reports that custom DNS is already off.
4. **Given** custom DNS is already active, **When** the user runs `dns-on`, **Then** the operation is idempotent without breaking or duplicating configuration.
5. **Given** the user activates unreachable or broken custom DNS servers, **When** `dns-on` performs its post-change name resolution check and it fails, **Then** the tool automatically rolls back to the previous DNS state and clearly informs the user of the rollback.
6. **Given** the user runs `dns-on` without the optional persistence flag, **When** the system reboots, **Then** the temporary custom DNS override does not need to persist and the machine starts with its normal default DNS behavior.
7. **Given** the user runs `dns-on` with the optional persistence flag, **When** the system reboots, **Then** the custom DNS override remains active after reboot until turned off with `dns-off`.

---

### User Story 2 - Configure DNS Servers and Named Presets (Priority: P1)

The user wants to set or change their preferred IPv4 and IPv6 DNS servers—or select from built-in or user-saved named presets such as `cloudflare`, `google`, and `quad9`—using `dns-set`. Saved servers and presets persist across reboots in a single small, human-readable configuration file.

**Why this priority**: Without configuring custom servers (or selecting a preset), `dns-on` has no target DNS servers to apply, and quick preset switching eliminates memorizing IP addresses.

**Independent Test**: Run `dns-set` with valid IPv4/IPv6 addresses, invalid addresses, and built-in/custom preset names, both while custom DNS is off and while custom DNS is on, and verify validation, persistence across reboots, and immediate application when active.

**Acceptance Scenarios**:

1. **Given** custom DNS is off, **When** the user runs `dns-set` with one or more valid IPv4 and/or IPv6 addresses, **Then** the servers are saved to the persistent configuration file and remain inactive until `dns-on` is run.
2. **Given** custom DNS is currently active, **When** the user runs `dns-set` with new valid addresses (or a preset name), **Then** the new servers are saved, applied immediately system-wide, and verified with the post-change lookup check (rolling back on failure).
3. **Given** the user runs `dns-set` with an invalid address or unknown preset name, **When** validation runs, **Then** the tool rejects the input with a clear one-line error message and leaves existing settings and active DNS untouched.
4. **Given** built-in presets (`cloudflare`, `google`, `quad9`), **When** the user runs `dns-set cloudflare` (or another preset name), **Then** the tool resolves the preset to its DNS server addresses and behaves identically to entering those addresses directly.
5. **Given** the user wants to reuse a custom server list, **When** the user saves a named preset, **Then** that preset is stored in the human-readable configuration file, survives reboots, and can subsequently be activated via `dns-set <preset-name>`.

---

### User Story 3 - Inspect DNS and System Manager Status (Priority: P2)

The user wants a quick, compact overview via `dns-status` showing whether custom DNS is on or off, which DNS servers are currently active, which system component is managing DNS on the machine, and the result of a quick test lookup.

**Why this priority**: Clear visibility lets the user confirm at a glance that DNS and the system network manager are behaving as expected.

**Independent Test**: Run `dns-status` in multiple states (custom DNS off, custom DNS on) and verify all four status facts are displayed accurately in four concise lines.

**Acceptance Scenarios**:

1. **Given** custom DNS is off, **When** the user runs `dns-status`, **Then** the output displays in four lines: custom DNS state (`off`), active DNS servers, detected system DNS manager (e.g., NetworkManager or openresolv), and the result of a quick lookup check.
2. **Given** custom DNS is on, **When** the user runs `dns-status`, **Then** the output reflects custom DNS state (`on`), the active custom DNS servers, the detected system DNS manager, and the lookup result.

---

### User Story 4 - Single-Command Install, Uninstall, Elevation, and Help (Priority: P3)

The user wants effortless setup and removal on a fresh Debian 13 (KDE) system without heavy extra dependencies: one command to install, one command to uninstall completely (restoring original DNS), automatic privilege elevation when run as a regular user, and concise `--help` output on every command.

**Why this priority**: Clean installation, zero-footprint removal, and ergonomic privilege handling make the tool practical on a fresh workstation without manual administration overhead.

**Independent Test**: On a fresh Debian 13 setup, run the single install command, invoke commands as a non-root user to verify automatic elevation prompts, view `--help` on each command, and run the single uninstall command to confirm complete removal and restored DNS.

**Acceptance Scenarios**:

1. **Given** a fresh Debian 13 (KDE) installation with only default system components, **When** the user runs the single install command, **Then** `dns-on`, `dns-off`, `dns-set`, and `dns-status` are ready to use without installing heavy external dependencies.
2. **Given** the user invokes a command requiring administrative privileges as a standard user, **When** the command runs, **Then** it automatically requests elevation rather than failing with a raw permission error.
3. **Given** any command (`dns-on`, `dns-off`, `dns-set`, `dns-status`), **When** the user passes `--help`, **Then** clear, concise English usage information is printed with no interactive menus.
4. **Given** `dnsctl` is installed (even if custom DNS is currently active), **When** the user runs the single uninstall command, **Then** custom DNS is cleanly turned off, original DNS behavior is restored, and all files installed by the tool are removed.

---

### Edge Cases

- **No servers configured yet**: What happens when the user runs `dns-on` before ever running `dns-set`? The tool exits cleanly with a clear one-line message instructing the user to set servers or choose a preset with `dns-set` first.
- **No internet / unreachable DNS during post-change check**: If the quick post-change lookup fails (for example, unreachable server or offline network), `dns-on` or an active `dns-set` automatically rolls back to the previous DNS state and informs the user.
- **Interrupted or partial state**: If `dns-off` is run after an unexpected crash, reboot, or external network change, it safely cleans up any tool-managed override and restores default DNS behavior without failing.
- **Mixed IPv4 and IPv6 servers**: If the user passes both IPv4 and IPv6 addresses to `dns-set`, both are validated, saved, and applied in order; malformed addresses (e.g., out-of-range octets, invalid IPv6 syntax, hostnames instead of IPs) are rejected.
- **System DNS manager detection**: If neither NetworkManager nor openresolv is active/detected, or if the active DNS manager cannot be determined, the tool reports a clear diagnostic error rather than silently modifying the wrong configuration.
- **Corrupted or missing configuration file**: If the human-readable config file is missing, defaults are used cleanly; if malformed, the tool reports a clear error pointing to the issue without crashing unpredictably.
- **User cancels elevation**: If the user declines privilege elevation, no system DNS changes are made and exit status reflects cancellation.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST provide four directly invocable terminal commands: `dns-on`, `dns-off`, `dns-set`, and `dns-status`, plus single-command installation and uninstallation.
- **FR-002**: `dns-on` MUST apply the user's configured custom DNS servers system-wide and report which system DNS manager was used.
- **FR-003**: `dns-on` MUST support an optional flag to persist the active custom DNS override across reboots; by default, active overrides are non-persistent across reboots.
- **FR-004**: `dns-off` MUST remove any active custom DNS override and restore the system's original default DNS behavior cleanly without leaving stale state.
- **FR-005**: Every command (`dns-on`, `dns-off`, `dns-set`, `dns-status`) MUST be idempotent, so running it repeatedly or out of order (such as `dns-off` when already off) never produces errors or corrupts DNS state.
- **FR-006**: `dns-set <server> [server...]` MUST accept one or more IPv4 and/or IPv6 DNS server addresses, validate every address, and reject invalid inputs with a clear one-line error message without altering saved or active settings.
- **FR-007**: When custom DNS is already active, `dns-set` MUST immediately apply the newly configured servers system-wide.
- **FR-008**: System MUST provide built-in named presets (`cloudflare`, `google`, `quad9`) and allow the user to save and reuse custom named presets; passing a preset name to `dns-set` MUST behave identically to passing its IP addresses.
- **FR-009**: User settings (selected servers and custom presets) MUST persist across reboots in a single small, human-readable configuration file.
- **FR-010**: System MUST automatically detect whichever system component currently manages DNS on the Debian 13 host (supporting both NetworkManager and openresolv) and inform the user which manager was detected.
- **FR-011**: After applying or updating active custom DNS (`dns-on` or active `dns-set`), the system MUST perform a brief post-change name resolution check; if resolution fails, the system MUST automatically roll back to the previous DNS configuration and inform the user.
- **FR-012**: `dns-status` MUST output a compact summary (4 lines) showing: custom DNS active state (on/off), active DNS servers, detected system DNS manager, and the result of a quick test DNS lookup.
- **FR-013**: When an operation requires elevated privileges and is invoked by a non-root user, the tool MUST request elevation automatically rather than failing with a raw permission error.
- **FR-014**: Every command MUST finish quickly (well under one second under normal operation), print concise output (a few clear lines maximum, with one-line success/error messages), provide `--help` documentation, and contain no interactive menus.
- **FR-015**: The tool MUST run on a fresh Debian 13 (KDE) installation using only default system tools/runtimes without requiring heavy third-party dependencies.
- **FR-016**: Single-command uninstallation MUST restore original DNS behavior if custom DNS is active and remove all files created or installed by the tool.
- **FR-017**: All user-facing messages, help text, code, and code comments MUST be in English.
- **FR-018**: System MUST remain strictly within scope and MUST NOT include DNS-over-HTTPS, DNS-over-TLS, a GUI or tray icon, per-application DNS routing, local DNS caching, ad blocking, or support for non-Debian distributions.

### Key Entities *(include if feature involves data)*

- **DNS Configuration**: Persistent user settings stored in one small human-readable file, consisting of the currently selected custom DNS server list (IPv4/IPv6 addresses) and user-defined named presets.
- **Preset**: A named alias mapping a memorable label (built-in such as `cloudflare`, `google`, `quad9`, or user-defined) to one or more valid IPv4/IPv6 DNS server addresses.
- **Runtime Override State**: Ephemeral state tracking whether a custom DNS override is currently active, which system DNS manager is handling it, and the prior DNS state needed for clean restoration or automatic rollback.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Switching from default DNS to custom DNS (`dns-on`) and back to default (`dns-off`) completes in 2 commands, leaving the system's active DNS servers and configuration identical to their pre-override state after `dns-off`.
- **SC-002**: All core commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`) complete in under 1 second during normal operation (excluding waiting for elevation input).
- **SC-003**: Applying an unreachable or invalid-resolving DNS server triggers automatic rollback to the working prior DNS state within a bounded timeout, leaving name resolution functional immediately afterward.
- **SC-004**: Installing on a fresh Debian 13 (KDE) system requires 1 command with zero extra package installations, and uninstalling requires 1 command that leaves 0 leftover tool files and functional default DNS.
- **SC-005**: Every command's normal output stays concise (one line for success/error actions; 4 lines for `dns-status`), and the entire codebase remains small enough for a single developer to read and understand within a few minutes.

## Assumptions

- Target environment is a single-user workstation running Debian 13 (Trixie) with KDE, using either NetworkManager or openresolv to manage system DNS.
- Built-in presets use standard public DNS resolver addresses: `cloudflare` (`1.1.1.1`, `1.0.0.1`), `google` (`8.8.8.8`, `8.8.4.4`), and `quad9` (`9.9.9.9`, `149.112.112.112`) (with optional IPv6 equivalents if appropriate during design).
- Normal operation assumes network connectivity is available when performing the post-change test lookup; when offline, `dns-on` treats failed lookup as a failed verification and rolls back safely unless the user intentionally overrides or is online.
- "System-wide" applies to the host's active DNS resolution path for the single workstation user, not per-application or container-isolated namespaces.
- Automatic privilege elevation uses standard desktop/terminal elevation available on Debian 13 (e.g., prompting once for credentials when invoked without root privileges).
