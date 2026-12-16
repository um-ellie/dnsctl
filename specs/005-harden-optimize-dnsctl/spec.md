# Feature Specification: Harden and Optimize dnsctl Reliability, Performance, and Simplicity

**Feature Branch**: `005-harden-optimize-dnsctl`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "همه موارد بالا را وارد چرخه spec-kit کنید لطفا (کاهش احتمال خطاها و رفع باگ‌های پنهان، حذف پیچیدگی‌ها، بهبود عملکرد، و بهبود قابلیت‌های برنامه)"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Reliable DNS Switching, Rollback, and Configuration Consistency (Priority: P1)

As a user switching DNS servers on Linux or Windows, I want DNS changes, verification, and rollbacks to handle IPv4 and IPv6 independently, keep saved preferences synchronized with active system DNS, and verify resolution against the newly applied DNS servers rather than stale local caches.

**Why this priority**: Preventing silent DNS leaks, corrupted static/DHCP restoration, and out-of-sync configuration/system state directly protects user connectivity and trust in the tool.

**Independent Test**: Can be fully tested by switching DNS on a system with mixed IPv4 static and IPv6 automatic settings, simulating a configuration write failure during an active `set`, and verifying lookup behavior against an isolated or non-cached domain.

**Acceptance Scenarios**:

1. **Given** a system interface with static IPv4 DNS and automatic (DHCP) IPv6 DNS, **When** the user enables custom DNS and then disables it, **Then** IPv4 returns to its exact prior static servers and IPv6 returns to automatic (DHCP) without overwriting IPv4.
2. **Given** a system with previously configured IPv6 DNS servers, **When** the user applies a custom configuration containing only IPv4 servers, **Then** DNS queries do not continue using the old IPv6 servers.
3. **Given** custom DNS is currently active, **When** the user updates the servers and persisting the configuration fails, **Then** the active system DNS is rolled back to the previous working servers so system state and saved configuration remain consistent.
4. **Given** a user applies new DNS servers, **When** the verification check runs, **Then** it confirms resolution via the newly configured DNS servers rather than returning a false positive from a local cache or static hosts entry.
5. **Given** a user in an offline or private network where the default public test domain is unreachable, **When** they specify a custom verification domain or explicitly opt out of verification, **Then** DNS switching succeeds without a false rollback.

---

### User Story 2 - Fast, Low-Overhead Execution and Verification (Priority: P2)

As a user running `dnsctl` commands interactively or in scripts, I want status checks, DNS switches, and failure rollbacks to complete quickly without unnecessary waiting or redundant system queries.

**Why this priority**: Reducing multi-second delays on failed lookups and eliminating duplicate queries to system network managers makes daily CLI usage noticeably snappier.

**Independent Test**: Can be fully tested by timing `dns-on` on both healthy and unreachable DNS servers and verifying that status and apply operations query the underlying network manager only once per needed piece of data.

**Acceptance Scenarios**:

1. **Given** a newly applied DNS server is unreachable, **When** the verification check runs, **Then** retries use short progressive intervals so the failure and rollback complete in under 4 seconds rather than waiting through long fixed delays.
2. **Given** a user runs `dns-status`, `dns-on`, or `dns-set`, **When** the tool inspects the active network manager and DNS state, **Then** it reuses already retrieved manager and adapter information within the same command execution instead of repeating identical system queries.

---

### User Story 3 - Broader System Compatibility and Preset Discovery (Priority: P3)

As a Linux or cross-platform user, I want `dnsctl` to work on modern systems that use standard system stub resolvers and to let me easily discover built-in DNS presets and their addresses.

**Why this priority**: Supporting modern default Linux DNS managers expands compatibility out of the box, and exposing presets removes guesswork for users.

**Independent Test**: Can be tested on a Linux system using the standard system stub resolver without `openresolv` or `NetworkManager`, and by invoking the preset listing/help output.

**Acceptance Scenarios**:

1. **Given** a Linux system where the active DNS manager is the standard system stub resolver (without `openresolv` or `NetworkManager`), **When** the user runs `dns-on`, `dns-off`, `dns-set`, or `dns-status`, **Then** `dnsctl` detects the manager, applies/restores DNS cleanly, and reports accurate status.
2. **Given** a user wants to choose a built-in DNS provider, **When** they request the preset list or view help, **Then** `dnsctl` displays all available presets (`cloudflare`, `google`, `quad9`) along with their corresponding server addresses.

---

### User Story 4 - Simplified Maintenance, Elevation, and IP Validation (Priority: P4)

As a user and maintainer, I want command shortcuts, privilege elevation, and IP address validation to be simple, consistent, and free of fragile edge cases.

**Why this priority**: Removing duplicate command wrappers, brittle elevation temp-file handling, and incomplete IPv6 validation reduces long-term maintenance bugs.

**Independent Test**: Can be tested by running elevated commands with special characters or error output, invoking all command aliases after installation, and passing standard plus IPv4-mapped IPv6 addresses to `dns-set`.

**Acceptance Scenarios**:

1. **Given** a non-privileged user runs a mutating command on Windows, **When** privilege elevation occurs, **Then** standard output, error output, and exit codes are preserved accurately without fragile command-string quoting issues.
2. **Given** a user installs `dnsctl` on Windows, **When** they run `dnsctl`, `dns-on`, `dns-off`, `dns-set`, or `dns-status`, **Then** all shortcuts work identically without requiring duplicate wrapper logic to be maintained separately.
3. **Given** a user provides a valid standard IPv6 address or an IPv4-mapped IPv6 address, **When** they run `dns-set`, **Then** the address is accepted, while malformed addresses continue to be rejected.

---

### Edge Cases

- What happens when a user runs `dns-set` with `--no-verify` or a custom test domain while DNS is off vs. while DNS is on? Saving while off does not perform a lookup; applying while on respects the custom test domain or skip-verification flag.
- What happens when multiple network adapters are active simultaneously (e.g., Ethernet plus VPN)? The active default-route selection deterministically picks the highest-priority up interface.
- What happens when the user's system has `openresolv`, `NetworkManager`, and a system stub resolver? Manager detection follows a clear, predictable priority order and never leaves partial configuration across multiple managers.
- What happens when `apply` succeeds but persisting the configuration file fails (e.g., disk full or permission error)? The tool rolls back the active DNS change so the system does not drift from the saved configuration.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST track and restore IPv4 and IPv6 DNS configurations independently so restoring automatic (DHCP) settings on one IP family never clears or overwrites static settings on the other.
- **FR-002**: When applying custom DNS servers for a single IP family (e.g., IPv4-only), System MUST ensure stale custom or prior DNS servers on the other IP family do not remain active and bypass the configured DNS.
- **FR-003**: When updating servers while custom DNS is active, System MUST keep the active system DNS state and the persisted configuration synchronized, rolling back the active DNS change if persisting the configuration fails.
- **FR-004**: Lookup verification MUST query DNS resolution directly against the active resolver rather than relying solely on local host tables or cached entries, while supporting a user-configurable test domain and an explicit option to skip verification for offline/private networks.
- **FR-005**: Lookup verification retries MUST use short progressive backoff intervals so healthy switches complete rapidly and failed switches roll back within a bounded short window.
- **FR-006**: Commands MUST reuse detected manager and adapter/server state within a single invocation rather than issuing duplicate queries to the underlying system DNS manager.
- **FR-007**: System MUST support standard Linux system stub resolver management alongside existing supported managers, with deterministic detection order.
- **FR-008**: System MUST provide a way for users to view all built-in presets and their IP addresses via CLI help or a listing command.
- **FR-009**: Command shortcuts and privilege elevation MUST preserve exit codes and separate normal output from error output reliably without requiring duplicate per-command wrapper implementations.
- **FR-010**: IP address validation MUST accurately validate IPv4 and IPv6 addresses, including valid IPv4-mapped IPv6 formats, and reject malformed addresses with the standard invalid-input exit code.

### Key Entities *(include if feature involves data)*

- **DNS Configuration**: Persisted user-selected DNS server list (IPv4 and/or IPv6 addresses) that remains synchronized with active state on updates.
- **Adapter / Manager Snapshot**: Per-IP-family (IPv4, IPv6) pre-change state (automatic vs. static and server list) used for exact restoration on disable or rollback.
- **Built-in Preset**: Named group of trusted public DNS server addresses (e.g., `cloudflare`, `google`, `quad9`) discoverable by users.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of mixed IPv4/IPv6 restore and single-family switch scenarios preserve or restore each IP family's exact prior state without cross-family clobbering.
- **SC-002**: Failed lookup verification triggers rollback and exits in under 4 seconds total (down from ~11 seconds), while healthy switches verify in under 1 second.
- **SC-003**: Redundant system manager queries per command execution are reduced by at least 50% compared to current behavior.
- **SC-004**: Users on Linux systems with a standard system stub resolver can enable, check, and disable custom DNS with 100% parity with existing supported managers.
- **SC-005**: All existing automated tests continue to pass with zero regressions, and new automated tests cover all reliability, performance, compatibility, and validation improvements.

## Assumptions

- Users on private or air-gapped networks who cannot reach the default public test domain will either configure a reachable internal test domain or pass the explicit skip-verification option; default behavior remains safe-by-default with verification enabled.
- Existing exit code categories (`1` through `10`) remain unchanged to preserve backward compatibility for scripts.
- Existing CLI commands (`dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`) remain unchanged in their default behavior.
