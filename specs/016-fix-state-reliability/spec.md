# Feature Specification: Fix State Reporting, Elevation, Lookup, and Interruption Reliability

**Feature Branch**: `016-fix-state-reliability`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "Fix correctness and reliability problems in the existing 'dns' Linux CLI, so that what it reports always matches the real state of the system."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Cross-Manager Override Discovery and Cleanup (Priority: P1)

A Linux user enabled custom DNS using one DNS manager (for example, `NetworkManager` or `systemd-resolved`). Later, another DNS manager with higher detection priority (for example, `openresolv`) becomes available on the system. When the user runs `dns status`, `dns off`, or `dns uninstall`, the tool inspects all supported managers—not just the single highest-priority one—and accurately reports, disables, or removes every active override, naming which manager owns each override. If any override cannot be removed, it reports the failure clearly, exits non-zero, and prints a manual recovery command.

**Why this priority**: Leaving an active DNS override behind while claiming "already off" directly misleads users and breaks network trust.

**Independent Test**: Seed an active override for a lower-priority manager (e.g., `NetworkManager` drop-in or `systemd-resolved` state) while a higher-priority manager (`openresolv`) is installed and inactive. Run `dns status`, `dns off`, and `dns uninstall`. Verify `status` reports the real active override and manager, `off` removes it (instead of claiming "already off"), and a failing removal exits non-zero with a manual recovery command.

**Acceptance Scenarios**:

1. **Given** an active override exists under `NetworkManager` or `systemd-resolved` while `openresolv` is currently the top detected manager with no override, **When** the user runs `dns status`, **Then** status reports `Custom DNS : on`, the active server(s) if readable, and the manager(s) holding the active override.
2. **Given** an active override exists under any supported manager (or multiple managers simultaneously), **When** the user runs `dns off`, **Then** every active override across all supported managers is removed, each removed manager/override is reported clearly, and exit code is `0` only if all removals succeed.
3. **Given** an active override exists under any supported manager and cannot be removed or reverted, **When** the user runs `dns off` or `dns uninstall`, **Then** the tool reports which manager's override failed to clear, prints the corresponding manual recovery command, and exits with a non-zero status.
4. **Given** no active override exists in any supported manager, **When** the user runs `dns off`, **Then** it reports that custom DNS is already off (naming the detected manager, if any) and exits `0` (idempotent).
5. **Given** an active override exists under any supported manager, **When** the user runs `dns uninstall`, **Then** it detects, reverts, verifies, and reports the override (or fails honestly with manual recovery commands if anything remains).

---

### User Story 2 - Preserve User Settings Across Privilege Elevation (Priority: P1)

A non-root user runs `dns on`, `dns off`, or active `dns set` with `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, or `XDG_CONFIG_HOME` set in their environment. When the command re-runs itself with elevated privileges, only the specific environment variables this tool needs are forwarded, so the command behaves identically before and after elevation and never silently drops the user's configuration path or test domain.

**Why this priority**: Silently dropping user settings during privilege elevation causes commands to look at the wrong config file or probe the wrong domain and trigger spurious failures or rollbacks.

**Independent Test**: Run `dns on` and active `dns set` as a simulated non-root user with custom `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, and `XDG_CONFIG_HOME` plus an unrelated dummy environment variable. Inspect the recorded elevation invocation and resulting behavior to verify that only the needed variables are forwarded and settings behave identically before and after elevation.

**Acceptance Scenarios**:

1. **Given** a non-root user sets `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, and/or `XDG_CONFIG_HOME` (and also has unrelated environment variables set), **When** the tool re-runs itself with `sudo`, **Then** only the variables the tool needs are passed through to the elevated process—unrelated variables are not forwarded.
2. **Given** a non-root user stores their config under a custom `DNS_CONFIG_DIR` or `XDG_CONFIG_HOME`, **When** running `dns on` or active `dns set`, **Then** both the pre-elevation check and the post-elevation execution read and write that exact same config location.
3. **Given** a non-root user sets a custom `DNS_TEST_DOMAIN`, **When** running `dns on` or active `dns set`, **Then** the post-elevation lookup verification probes that exact domain instead of reverting to the default domain.

---

### User Story 3 - Direct Server Lookup Verification & 3-Second Timeout (Priority: P2)

When verifying DNS after enabling or switching servers, if `dig` is available, the tool queries the configured DNS server(s) directly so that cached entries or `/etc/hosts` cannot produce a false positive when the configured server is unreachable. It succeeds if at least one configured server answers. When `dig` is not available, it falls back to the existing system lookup and explicitly tells the user that the check is indirect. The default per-attempt lookup timeout is 3 seconds so slow links do not trigger needless rollbacks.

**Why this priority**: False-positive checks hide dead DNS servers, while a 1-second timeout causes valid DNS setups on slow links to roll back unnecessarily.

**Independent Test**:
- With a mock `dig` in `PATH`: verify direct queries go to each configured server, `/etc/hosts` or system lookup cannot mask dead servers, at least one responding server passes the check, and all servers failing causes rollback.
- Without `dig` in `PATH`: verify fallback to system lookup with output clearly stating the check is indirect.
- Verify the default timeout passed to `dig` / `timeout` is 3 seconds.

**Acceptance Scenarios**:

1. **Given** `dig` is installed and multiple servers are configured where at least one answers and another is dead, **When** lookup verification runs, **Then** the tool queries the configured servers directly with a 3-second default timeout and succeeds.
2. **Given** `dig` is installed and all configured servers fail to answer (even if system lookup or `/etc/hosts` would succeed), **When** lookup verification runs, **Then** verification fails and triggers rollback.
3. **Given** `dig` is not installed, **When** lookup verification runs, **Then** the tool falls back to the existing system lookup with a 3-second default timeout and explicitly indicates that the lookup check is indirect.
4. **Given** a user runs `dns status` (without `--fast`), **When** the lookup probe runs, **Then** it uses the same 3-second default timeout and indicates when the check is indirect if `dig` is unavailable.

---

### User Story 4 - Honest Interruption & Rollback Reporting (Priority: P2)

When a command is interrupted by a signal (`INT`, `TERM`, `HUP`), its message tells the user exactly what happened: whether nothing had been changed yet, whether previous DNS was actually restored, or whether restoring previous DNS failed—in which case it prints a manual recovery command.

**Why this priority**: Claiming "previous DNS restored" when nothing changed is confusing, and claiming it when rollback actually failed can leave users unknowingly broken.

**Independent Test**: Trigger signals during (a) a pre-change moment (nothing modified yet), (b) an active mutation where rollback succeeds, and (c) an active mutation where rollback fails. Confirm each prints the exact corresponding message, and case (c) includes a manual recovery command.

**Acceptance Scenarios**:

1. **Given** a signal interrupts execution before any DNS change has been made (rollback not armed), **When** the signal handler runs, **Then** it reports that execution was interrupted and nothing was changed, and exits with the signal exit code (`9`).
2. **Given** a signal interrupts execution after a DNS change was started and rollback succeeds, **When** the signal handler runs, **Then** it reports that execution was interrupted and previous DNS was restored, and exits with `9`.
3. **Given** a signal interrupts execution after a DNS change was started and rollback fails, **When** the signal handler runs, **Then** it reports that restoring previous DNS failed, prints a manual recovery command for the affected manager, and exits with `9`.
4. **Given** writing the config file fails during an active `dns set` transaction and rollback fails, **When** the error is reported, **Then** it states that rollback failed (with a manual recovery command) rather than falsely claiming previous DNS was restored.

---

### Edge Cases

- What happens when two different managers both have active overrides at the same time (e.g., `openresolv` interface `dns` AND `NetworkManager` drop-in `99-dns.conf`)? `dns status` reports both active managers, and `dns off` / `dns uninstall` removes both and fails non-zero if either fails to clear.
- What happens when `dns off` runs and no manager is currently detected as running, but a leftover state file or drop-in exists on disk (e.g., `99-dns.conf` or `dns.resolved.state`)? `dns off` still detects and removes the override artifact if removable, or reports the failure with a manual recovery command and exits non-zero.
- What happens when `sudo` runs with custom `DNS_TEST_DOMAIN` containing normal domain characters vs unset variables? Only variables that are actually set in the caller's environment are passed through; unset variables are not injected as empty strings.
- What happens when `dig` queries an IPv6 server address (e.g., `2001:4860:4860::8888`)? `dig` is invoked with `@<ip>` directly and respects the 3-second timeout.
- What happens when `dig` returns a DNS error response vs network timeout? Only a successful answer (`NOERROR`/exit `0` with no timeout) counts as answering; a dead server failing to respond returns failure.
- What happens when a signal arrives while `sudo` is waiting or before `backend_op apply` runs? Since rollback is not armed yet, the message states nothing was changed.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `dns off`, `dns status`, and `dns uninstall` MUST inspect all supported DNS managers (`openresolv`, `NetworkManager`, `systemd-resolved`) for active overrides rather than only the single highest-priority detected manager.
- **FR-002**: `dns status` MUST report the active manager(s) holding any discovered override (and clearly report when multiple managers have active overrides).
- **FR-003**: `dns off` MUST attempt to remove every active override found across all supported managers, reporting which manager(s) were cleared. If any override cannot be removed or reverted, it MUST report which manager failed, print a manual recovery command for that manager, and exit non-zero.
- **FR-004**: `dns off` MUST remain idempotent and exit `0` when no active override exists in any supported manager.
- **FR-005**: When re-executing via `sudo`, the tool MUST preserve only the environment variables it needs (`DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, plus existing testing override `DNS_ROOT` when set, and only when set in the caller environment) so behavior is identical before and after elevation. Unrelated environment variables MUST NOT be forwarded.
- **FR-006**: When `dig` is available, lookup verification MUST query the configured DNS server(s) directly (`@<server>`) and succeed if at least one configured server answers.
- **FR-007**: When `dig` is not available, lookup verification MUST fall back to the existing system lookup and explicitly inform the user that the check is indirect.
- **FR-008**: The default lookup timeout MUST be 3 seconds (for both direct `dig` queries and fallback system lookups).
- **FR-009**: Signal interruption messages (`INT`, `TERM`, `HUP`) MUST accurately report one of three exact outcomes: (a) nothing was changed, (b) previous DNS was restored, or (c) restoring previous DNS failed—accompanied by a manual recovery command.
- **FR-010**: Active config write failure rollback messages MUST likewise honestly report whether rollback succeeded or failed (with a manual recovery command on failure).
- **FR-011**: Each of the 4 problems MUST have a regression test in `linux/tests/test_dns.sh` that fails before the fix and passes after it. All existing tests MUST continue to pass, and tests MUST never touch host DNS settings.
- **FR-012**: Constraints MUST be respected: pure Bash, `dig` remains optional, no VPN-product-specific code or wording, and all code and comments in English.

### Key Entities

- **Active Manager Override**: An active DNS configuration managed by one of `openresolv` (`dns` interface), `NetworkManager` (`99-dns.conf`), or `systemd-resolved` (`dns.resolved.state`).
- **Elevation Environment Allowlist**: The minimal set of environment variables (`DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, and `DNS_ROOT` if set) passed through on `sudo` re-exec.
- **Lookup Result**: Direct answer status from querying configured server(s) via `dig`, or indirect system lookup result when `dig` is unavailable, using a 3-second default timeout.
- **Interruption Outcome**: One of `nothing changed`, `previous DNS restored`, or `restore failed` (with manual recovery command).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In 100% of cross-manager scenarios (e.g., `NetworkManager` or `systemd-resolved` override active while `openresolv` is installed and inactive, or multiple overrides active simultaneously), `dns status` reports the real active state and manager(s), and `dns off` / `dns uninstall` removes them or exits non-zero with a manual recovery command.
- **SC-002**: 100% of user-set `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, and `XDG_CONFIG_HOME` values produce identical behavior before and after `sudo` elevation, with 0 unrelated variables forwarded.
- **SC-003**: When `dig` is available, 100% of dead-server tests fail verification and roll back even when system lookup/`/etc/hosts` would succeed; when at least 1 of multiple configured servers answers, verification passes; when `dig` is absent, output explicitly states the check is indirect.
- **SC-004**: Default lookup timeout is 3 seconds across both direct and indirect lookup paths.
- **SC-005**: 100% of interruption test cases (pre-change, rollback succeeded, rollback failed) report the exact matching outcome, with a manual recovery command printed whenever rollback fails.
- **SC-006**: 100% of new regression tests and all existing tests pass without touching host DNS settings.

## Assumptions

- `dig` stays strictly optional; when present in `PATH`, it is used for direct queries to each configured server with a 3-second timeout per query (`+time=3 +tries=1`).
- Manual recovery commands match the existing documented commands for each manager:
  - `openresolv`: `sudo resolvconf -d dns`
  - `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dns.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dns.resolved.state`
- `DNS_ROOT` is included in the elevation allowlist alongside `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, and `XDG_CONFIG_HOME` so isolated tests work identically across elevation without leaking unrelated environment variables.
- When `dns on` succeeds via indirect fallback (no `dig`), the lookup note in its output clearly states `(indirect)` (e.g., `ok (indirect; install dig for direct server verification)` or similar concise wording).
- Existing exit codes (`0`–`10`) keep their current meanings.
- No VPN-product-specific logic, flags, or comments are added.
