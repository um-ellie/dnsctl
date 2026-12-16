# Feature Specification: Cross-Platform dnsctl (Linux & Windows 11)

**Feature Branch**: `003-cross-platform-dnsctl`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Extend dnsctl to support both Linux terminals and Windows 11 terminals with cleanly separated platform modules, a unified curl-based installation entry point that automatically detects the user's operating system, and a simple, accurate, practical design free of unnecessary complexity."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Unified OS-Detecting Installation & Clean Removal (Priority: P1)

A user on either Linux or Windows 11 wants to install `dnsctl` from their terminal using a single `curl`-based installation link/command. The installer automatically detects the user's operating system, installs only the components for that platform, makes the four standard commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`) available directly in the terminal, and provides a matching clean uninstallation path that restores original DNS before removing installed files.

**Why this priority**: A frictionless, OS-detecting single-link install experience is the entry point for both platforms and prevents users from having to manually pick platform-specific packages or setup steps.

**Independent Test**: Run the installation flow on a clean Linux environment and a clean Windows 11 environment; verify that only the corresponding platform files are installed, all four commands are callable from a new terminal session, and uninstalling restores original DNS and removes all tool files.

**Acceptance Scenarios**:

1. **Given** a user on a Linux terminal, **When** they run the `curl` installation command, **Then** the installer detects Linux, installs the Linux tool and command links, initializes default configuration if missing, and confirms installation without installing Windows files.
2. **Given** a user on a Windows 11 terminal, **When** they run the `curl` installation command, **Then** the installer detects Windows, installs the Windows tool and command wrappers, ensures the commands are available on the user's command path, and confirms installation without installing Linux files.
3. **Given** `dnsctl` is installed on either Linux or Windows 11 (even while custom DNS is active), **When** the user runs the platform uninstaller, **Then** custom DNS is turned off first to restore original DNS settings and all installed tool files and configuration are removed.

---

### User Story 2 - Consistent, Simple DNS Switching on Linux and Windows 11 (Priority: P1)

A user on either Linux or Windows 11 wants to use the exact same four simple commands (`dns-set`, `dns-on`, `dns-off`, `dns-status`) with identical presets (`cloudflare`, `google`, `quad9`) and custom IPv4/IPv6 addresses. Whenever custom DNS is enabled or updated, the system applies it safely, verifies name resolution, and automatically rolls back to the exact prior DNS state if application or verification fails or is interrupted.

**Why this priority**: Core DNS switching with automatic verification and exact rollback is the primary purpose of `dnsctl`; keeping commands and safety guarantees identical across both operating systems avoids user confusion.

**Independent Test**: On each platform (Linux and Windows 11), run `dns-set`, `dns-on`, `dns-status`, and `dns-off` with presets and custom IPs, and simulate a failing lookup to verify automatic rollback to the exact prior DNS state (including automatic/DHCP vs previous static DNS on Windows 11).

**Acceptance Scenarios**:

1. **Given** custom DNS is off on Linux or Windows 11, **When** the user runs `dns-set <preset or IPs>` followed by `dns-on`, **Then** the selected DNS servers are applied to the active system resolver/network connection, a resolution check passes, and a concise confirmation message is displayed.
2. **Given** no servers have been configured yet, **When** the user runs `dns-on`, **Then** the tool falls back to the `cloudflare` preset, applies and verifies it, and confirms activation.
3. **Given** custom DNS is active on Windows 11 (where the prior configuration was automatic/DHCP or a previous static DNS), **When** the user runs `dns-off`, **Then** the exact prior DNS configuration (automatic/DHCP or previous static servers) is restored cleanly and idempotently.
4. **Given** custom DNS is active with servers A and the user switches to servers B whose resolution check fails, **When** rollback triggers on either platform, **Then** servers A and the prior configuration are restored automatically and a clear one-line error is reported.
5. **Given** custom DNS is already off on either platform, **When** the user runs `dns-off`, **Then** the command succeeds idempotently without modifying unrelated network settings.

---

### User Story 3 - Non-Elevated Status & Safe Privilege/Concurrency Handling (Priority: P2)

A user wants to check DNS state at any time using `dns-status` without administrator/root privileges, receiving a consistent 4-line summary (`Custom DNS`, `Servers`, `Manager`, `Lookup`). Mutating commands (`dns-on`, `dns-off`, `dns-set`) request elevation only when needed and prevent concurrent mutations from corrupting DNS state.

**Why this priority**: Safe privilege boundaries and concurrency protection prevent accidental race conditions and unnecessary elevation prompts during routine status checks.

**Independent Test**: Run `dns-status` as a standard (non-admin/non-root) user on both platforms; invoke mutating commands without elevation to verify clean elevation handling or clear error; simulate concurrent execution to verify locking rejects overlapping runs.

**Acceptance Scenarios**:

1. **Given** a standard unprivileged user on Linux or Windows 11, **When** they run `dns-status`, **Then** the command completes without elevation prompts and outputs the 4-line status summary.
2. **Given** a user runs `dns-on`, `dns-off`, or `dns-set` without elevated privileges, **When** elevation is required, **Then** the tool requests/acquires elevation cleanly (or exits with a clear error message if elevation is unavailable or declined).
3. **Given** a DNS mutation command is already in progress, **When** a second mutation command is started concurrently, **Then** the second command exits immediately with a clear lock-held message without modifying DNS or configuration.

---

### User Story 4 - Cleanly Separated Platform Architecture & Isolated Testing (Priority: P2)

Maintainers want the Linux implementation and the Windows 11 implementation to live in cleanly separated directories with zero shared runtime dependencies, so changes or fixes for one operating system cannot break the other, and each platform has its own isolated test suite that never modifies the host machine's real DNS configuration.

**Why this priority**: Clean separation keeps both implementations small, readable, and free of cross-platform hacks or fragile abstraction layers.

**Independent Test**: Inspect repository layout to confirm distinct Linux and Windows directories; run the Linux isolated test suite and Windows isolated/mocked test suite independently and verify zero host DNS changes.

**Acceptance Scenarios**:

1. **Given** the project repository, **When** a developer inspects or modifies the Linux DNS logic, **Then** it resides in its own dedicated directory without any Windows-specific code mixed in.
2. **Given** the project repository, **When** a developer inspects or modifies the Windows 11 DNS logic, **Then** it resides in its own dedicated directory without any Linux-specific code mixed in.
3. **Given** a developer runs the test suite for either platform, **When** all tests execute, **Then** all DNS changes are simulated or isolated so the host machine's real DNS remains untouched.

---

### Edge Cases

- What happens on Windows 11 when multiple network adapters exist (e.g., Wi-Fi, Ethernet, virtual/VPN adapters)? Only active, connected physical/primary internet-facing adapters should be targeted, or the active default-route adapter, without breaking virtual/VPN adapters.
- What happens on Windows 11 if the user's adapter originally used automatic (DHCP) DNS vs custom static DNS before `dns-on`? The exact prior mode and server list must be recorded before overriding so `dns-off` restores the original mode accurately.
- What happens if `curl` is invoked on a machine with an unsupported operating system (e.g., macOS or an older unsupported shell)? The installer must fail immediately with a clear message naming the supported platforms (Linux and Windows 11).
- What happens if the configuration file is missing, empty, or corrupted on either platform? `dns-on` falls back safely to `cloudflare` without crashing.
- What happens if a user interrupts a DNS change mid-operation? Temporary state is cleaned up and the prior DNS configuration is preserved/restored.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The repository MUST organize Linux and Windows 11 implementations into cleanly separated directories with no mixed platform logic.
- **FR-002**: The project MUST provide a single `curl`-based installation entry point that automatically detects whether the user is on Linux or Windows 11 and installs only the matching platform's tool and commands.
- **FR-003**: Both Linux and Windows 11 MUST expose the same four user commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`) and unified entry command (`dnsctl <on|off|set|status>`), each supporting `-h` / `--help`.
- **FR-004**: Both platforms MUST support the same three built-in presets (`cloudflare`, `google`, `quad9`) and custom IPv4/IPv6 server addresses, validating all addresses before saving or applying.
- **FR-005**: Before applying a DNS change on either platform, the system MUST snapshot the exact prior DNS state (including automatic/DHCP vs static mode on Windows 11) so `dns-off` and automatic rollback restore it accurately.
- **FR-006**: Every `dns-on` and active `dns-set` operation MUST perform a post-change name resolution check (with brief retries) and automatically roll back to the exact prior DNS state if application or resolution fails.
- **FR-007**: `dns-status` MUST run without elevated/root privileges on both platforms and display a consistent 4-line summary (`Custom DNS`, `Servers`, `Manager`, `Lookup`).
- **FR-008**: Mutating operations (`dns-on`, `dns-off`, `dns-set`) MUST use single-instance locking to prevent concurrent DNS or configuration modifications.
- **FR-009**: Both platforms MUST provide an uninstaller that runs `dns-off` first to restore original DNS and then removes all installed tool files, command wrappers/links, and saved configuration.
- **FR-010**: Existing Linux behavior and its isolated mock-root test suite MUST remain intact with zero regressions.

### Key Entities *(include if feature involves data)*

- **DNS Configuration**: Stores the user's saved DNS server list (IPv4/IPv6) for `dns-on` on each platform.
- **Prior DNS Snapshot**: Stores the exact pre-override DNS state (off vs active servers on Linux; adapter identifier, DHCP/static mode, and prior servers on Windows 11) for exact restoration by `dns-off` and rollback.
- **Platform Installer**: OS-detecting entry point invoked via `curl` that dispatches to the Linux or Windows 11 installer without requiring manual platform selection.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Users on both Linux and Windows 11 can install `dnsctl` using a single `curl` command without manually choosing OS-specific scripts, completing installation in under 15 seconds.
- **SC-002**: All four commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`) behave identically from the user's perspective across Linux and Windows 11, with 100% command and preset parity.
- **SC-003**: 100% of simulated apply failures and lookup failures automatically roll back to the exact prior DNS state on both platforms without leaving broken DNS.
- **SC-004**: `dns-status` executes without elevation prompts and returns its 4-line output in under 4 seconds on both platforms.
- **SC-005**: Linux and Windows 11 codebases and test suites are completely separated and pass 100% of their respective isolated tests without modifying host DNS settings.

## Assumptions

- On Linux, `dnsctl` continues to target `openresolv` and `NetworkManager` with temporary per-session DNS overrides (resetting on reboot), preserving full compatibility with existing behavior.
- On Windows 11, DNS changes apply to the active network adapter(s) carrying network traffic; unlike Linux, Windows adapter DNS settings persist across reboots unless `dns-off` is run, so `dns-off` (and uninstall) must cleanly restore the recorded prior state (DHCP/automatic or previous static DNS).
- Windows 11 users run commands in standard Windows terminals (PowerShell / Windows Terminal or Command Prompt).
- Users have `curl` available (standard on modern Linux distributions and built into Windows 11).
