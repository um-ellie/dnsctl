# Feature Specification: Ephemeral NetworkManager Overrides & Reliable `systemd-resolved` Mode

**Feature Branch**: `017-ephemeral-nm-resolved`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "Make the existing 'dns' Linux CLI avoid persistent changes to operating system directories, and make its systemd-resolved mode reliable."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ephemeral NetworkManager Override & Safe `/etc` Migration (Priority: P1)

A Linux user on a NetworkManager system enables, checks, disables, or uninstalls `dns`. Instead of writing persistently into `/etc/NetworkManager/conf.d`, the tool writes its override under `/run/NetworkManager/conf.d` so that the override automatically disappears after a reboot. If a previous version of this tool left its own managed drop-in under `/etc/NetworkManager/conf.d`, the tool detects and safely removes it on `on`, `off`, and `uninstall`—while never touching any file in `/etc/NetworkManager/conf.d` that was not created by this tool. Both `dns status` and the docs clearly state that the override does not survive a reboot.

**Why this priority**: Avoiding persistent changes in `/etc` is a core architectural goal—every active override should be strictly ephemeral and clean up on reboot, while safely migrating users who still have an old tool-managed file in `/etc`.

**Independent Test**: Seed mock `/run/NetworkManager/conf.d` and `/etc/NetworkManager/conf.d`:
- Run `dns on` with an old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` and an unrelated custom `/etc/NetworkManager/conf.d/99-dns.conf` (in a separate test) or another file. Confirm the tool writes the new override to `/run/NetworkManager/conf.d/99-dns.conf`, removes only the tool-managed `/etc` file, and never touches non-tool files.
- Confirm `dns status` clearly states that the active NetworkManager override does not survive a reboot.
- Confirm `dns off` and `dns uninstall` remove both `/run` override and any tool-managed `/etc` file, while leaving non-tool files untouched.

**Acceptance Scenarios**:

1. **Given** NetworkManager is active, **When** the user runs `dns on` or active `dns set`, **Then** the override is written under `/run/NetworkManager/conf.d/99-dns.conf` (not `/etc/NetworkManager/conf.d/99-dns.conf`).
2. **Given** a file previously created by this tool (matching the tool's managed marker header) exists at `/etc/NetworkManager/conf.d/99-dns.conf`, **When** the user runs `dns on`, `dns off`, or `dns uninstall`, **Then** the tool detects it, safely removes it, reloads NetworkManager, and reports the removal.
3. **Given** a file exists at `/etc/NetworkManager/conf.d/99-dns.conf` that was **not** created by this tool (missing the tool's managed marker header), **When** the user runs `dns on`, `dns off`, or `dns uninstall`, **Then** the tool never deletes or modifies it and warns the user about the unmanaged file.
4. **Given** an active NetworkManager override exists under `/run/NetworkManager/conf.d`, **When** the user runs `dns status`, **Then** output clearly states that the override is ephemeral and does not survive a reboot.

---

### User Story 2 - Reliable `systemd-resolved` Routing, Real Upstream Status & Exact Rollback (Priority: P1)

A Linux user on a `systemd-resolved` system enables `dns`. All DNS queries are routed strictly to the user's chosen servers—not leaked to DNS servers configured on other links. When the user runs `dns status`, the `Servers` line displays the real upstream DNS servers instead of the local stub address `127.0.0.53`. When the user runs `dns off` or a rollback occurs, the link is returned to the DNS settings it had before; if exact restoration cannot be guaranteed, the tool reports that honestly and prints a manual recovery command.

**Why this priority**: Routing queries to other links or showing `127.0.0.53` makes `systemd-resolved` mode unreliable and misleading; failing to restore prior link DNS breaks connectivity.

**Independent Test**: Using mock `resolvectl` and `resolv.conf`:
- Verify `dns on` configures routing domain `~.` and default-route behavior on the target link so all queries go to the chosen servers (not other links).
- Verify `dns status` displays the real upstream servers rather than `127.0.0.53`.
- Verify `dns off` and rollback restore the prior link DNS settings saved before the change (or revert cleanly if no prior custom DNS existed), and if restoration cannot be guaranteed or fails, the tool reports it clearly and prints a manual recovery command.

**Acceptance Scenarios**:

1. **Given** `systemd-resolved` is active, **When** the user runs `dns on` or active `dns set`, **Then** the tool sets both the chosen DNS servers and catch-all routing domain (`~.`) and default-route enabled on the target link so all DNS queries use the chosen servers rather than other links' DNS servers.
2. **Given** `/etc/resolv.conf` contains the `systemd-resolved` stub `127.0.0.53`, **When** the user runs `dns status`, **Then** the tool shows the real upstream DNS servers (from active override state or `resolvectl` status) instead of `127.0.0.53`.
3. **Given** the link had prior DNS settings (servers, domains, default-route) before `dns on`, **When** the user runs `dns off` or rollback occurs, **Then** the tool restores those prior settings on the link and reports restoration.
4. **Given** restoring the link's exact prior DNS settings fails or cannot be guaranteed (e.g., `resolvectl` command fails or prior state cannot be read), **When** `dns off` or rollback runs, **Then** the tool reports that exact restoration could not be guaranteed/completed, prints a manual recovery command, and exits non-zero (for `off`).

---

### User Story 3 - Home-Only Layout, Security Trade-Off Documentation & Real-System Checklist (Priority: P2)

A user reads the documentation to understand where files live, how reboot behavior works, the security trade-off of running a Home-directory executable with `sudo`, and how to manually verify real `NetworkManager` and `systemd-resolved` systems (including across a reboot).

**Why this priority**: Clear documentation sets accurate expectations about ephemerality, `sudo` trust boundaries, and real-world verification beyond mock tests.

**Independent Test**: Review `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, and the manual test checklist to confirm all requirements are clearly and consistently documented.

**Acceptance Scenarios**:

1. **Given** a user checks file locations, **When** inspecting install/config paths, **Then** the executable and all user configuration stay inside the user's Home directory.
2. **Given** a user reads `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md`, **When** reviewing security notes, **Then** the trade-off is clearly documented: an executable in Home that is run with `sudo` can be modified by any program running as that user.
3. **Given** a user wants to validate on a real system, **When** following the manual test checklist, **Then** it covers both a real `systemd-resolved` system and a real `NetworkManager` system, including reboot behavior.

---

### Edge Cases

- What happens when an old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` exists alongside an unrelated user file like `/etc/NetworkManager/conf.d/10-custom.conf`? Only the tool-managed `99-dns.conf` is removed; `10-custom.conf` is never touched.
- What happens when `/etc/NetworkManager/conf.d/99-dns.conf` exists but was written by a user or another tool (does not start with the tool's managed marker `# Managed by dns; do not edit manually.`)? It is never removed or modified, and a warning is emitted so the user knows it was left untouched.
- What happens when `/etc/NetworkManager/conf.d/99-dns.conf` is a symlink? It is treated as unmanaged and never blindly followed/deleted as a tool-created config.
- What happens on `systemd-resolved` when the target link changes between `dns on` and `dns set`? The previous link is restored to its captured prior settings (or reverted if none were saved) before the new link is configured.
- What happens on `systemd-resolved` when `resolvectl dns`, `resolvectl domain`, or `resolvectl default-route` is unavailable or fails? The failure is detected, rollback runs, and honest recovery guidance is printed.
- What happens when `/etc/resolv.conf` only lists `127.0.0.53` and `dns` is currently `off`? `dns status` queries `resolvectl` for the real upstream DNS servers (or reports `none` if none are available) rather than blindly displaying the stub `127.0.0.53`.
- What happens when `dns` removes `/run/NetworkManager/conf.d/99-dns.conf` or `/etc/NetworkManager/conf.d/99-dns.conf` and NetworkManager is stopped? The file is still removed and a warning explains live reload was skipped.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The executable and all user configuration MUST stay inside the user's Home directory (`$HOME/.local/bin/dns` and `${XDG_CONFIG_HOME:-$HOME/.config}/dns/config` by default).
- **FR-002**: In `NetworkManager` mode, the active override MUST be written under `/run/NetworkManager/conf.d/99-dns.conf` (respecting `DNS_ROOT`) rather than `/etc/NetworkManager/conf.d/99-dns.conf`.
- **FR-003**: `dns status` and documentation MUST clearly state that the `NetworkManager` override under `/run/NetworkManager/conf.d` does not survive a reboot.
- **FR-004**: On `dns on`, `dns off`, and `dns uninstall`, the tool MUST detect and safely remove any override file previously created by this tool at `/etc/NetworkManager/conf.d/99-dns.conf` (identified by its managed header marker and regular-file check, never touching symlinks or non-matching files). Files not created by this tool MUST never be modified or deleted.
- **FR-005**: If an unmanaged `/etc/NetworkManager/conf.d/99-dns.conf` is found (missing the tool's marker header or a symlink), the tool MUST leave it untouched and print a warning.
- **FR-006**: In `systemd-resolved` mode, applying custom DNS MUST route all DNS queries to the chosen servers on the target link (setting DNS servers, catch-all routing domain `~.`, and default-route enabled) so queries do not leak to DNS servers of other links.
- **FR-007**: In `systemd-resolved` mode, `dns status` MUST display the real upstream DNS servers rather than the local stub address `127.0.0.53` (using the active override state when `on`, or `resolvectl` upstream servers when available).
- **FR-008**: In `systemd-resolved` mode, `dns off` and rollback MUST return the link to the DNS settings it had before `dns on` (prior DNS servers, domains, and default-route state saved in the ephemeral `/run/dns.resolved.state` file). If exact restoration fails or cannot be guaranteed, the tool MUST report that honestly, print a manual recovery command, and exit non-zero for `off`.
- **FR-009**: `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` MUST document the security trade-off that an executable in Home run with `sudo` can be modified by any program running as that user, as well as the ephemeral `/run/NetworkManager/conf.d` behavior and `systemd-resolved` behavior.
- **FR-010**: Mock-based tests in `linux/tests/test_dns.sh` MUST cover every requirement, including migration from the old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` and preservation of unmanaged `/etc` files.
- **FR-011**: A concise manual test checklist MUST be provided in documentation for verifying both a real `systemd-resolved` system and a real `NetworkManager` system, including reboot behavior.
- **FR-012**: Constraints MUST hold: pure Bash, no new mandatory dependencies, no permanent system services or hooks, and all code and comments in English.

### Key Entities

- **Tool-Managed Marker**: The header line `# Managed by dns; do not edit manually.` identifying NetworkManager drop-in files created by this tool.
- **Ephemeral NetworkManager Drop-in**: `${ROOT}/run/NetworkManager/conf.d/99-dns.conf` (does not survive reboot).
- **Legacy Tool-Managed `/etc` Drop-in**: `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf` containing the managed marker header (migrated/removed safely; unmanaged files never touched).
- **Saved `systemd-resolved` Link Snapshot**: Ephemeral `${ROOT}/run/dns.resolved.state` recording the target `INTERFACE`, active `SERVERS`, and prior link state (`PREV_DNS`, `PREV_DOMAINS`, `PREV_DEFAULT_ROUTE`) so `off` and rollback can restore exact pre-change settings.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 0 new persistent files are written under `/etc` during normal `dns` install, configure, enable, disable, or uninstall flows.
- **SC-002**: 100% of NetworkManager override writes go to `/run/NetworkManager/conf.d/99-dns.conf`; 100% of tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` files are safely removed on `on`, `off`, and `uninstall`; 0 unmanaged files are ever modified or deleted.
- **SC-003**: 100% of `systemd-resolved` enable operations configure catch-all routing (`~.`) and default-route on the target link so all DNS queries target the chosen servers.
- **SC-004**: 100% of `dns status` runs on stub-resolver systems display real upstream DNS servers instead of `127.0.0.53`.
- **SC-005**: 100% of `systemd-resolved` `off` and rollback tests restore prior link settings or report inability honestly with a manual recovery command and non-zero exit (for `off`).
- **SC-006**: All 4 docs (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`) document the Home+`sudo` security trade-off and `/run` ephemerality, and include (in docs) a short manual test checklist covering real `systemd-resolved` and `NetworkManager` systems including reboot behavior.
- **SC-007**: 100% of existing and new mock-based tests pass without touching host DNS settings.

## Assumptions

- The tool's managed marker header for NetworkManager drop-ins is `# Managed by dns; do not edit manually.` (already used by this repository).
- In `systemd-resolved` mode, `resolvectl dns <iface> <servers...>`, `resolvectl domain <iface> ~.`, and `resolvectl default-route <iface> yes` are the standard commands to force all queries through the chosen servers on the target link.
- Capturing prior link state parses `resolvectl dns <iface>`, `resolvectl domain <iface>`, and `resolvectl default-route <iface>` output before mutating the link. If prior state cannot be captured or restoration fails, the tool records/reports that exact restoration is not guaranteed and prints a manual recovery command.
- Note on `systemd-resolved` stub address: `127.0.0.53` (and `127.0.0.54` if present) are treated as local stub addresses and filtered out when showing upstream servers in `dns status`.
- No permanent systemd units, dispatcher hooks, or NetworkManager plugins are introduced.
