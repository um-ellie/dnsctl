# Feature Specification: User-Local Linux Installation (`~/.local`)

**Feature Branch**: `004-linux-user-local-install`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Install dnsctl on Linux in the user's .local directory instead of /usr/local/bin."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rootless Installation in User `.local` Directory (Priority: P1)

A Linux user wants to install `dnsctl` and its four commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`) into their own user-local directory (`~/.local/bin`) instead of the system-wide `/usr/local/bin` directory, so installing via `curl` does not modify system binary directories or require root privileges just to copy the tool.

**Why this priority**: Keeps the user's system directories clean, aligns Linux installation with Windows 11's user-scoped installation, and removes the need for elevated privileges during installation.

**Independent Test**: Run the Linux installer as a regular unprivileged user (in an isolated mock home/root environment) and verify that `dnsctl` and its four command links are installed inside the user's `.local/bin` directory without writing to `/usr/local/bin` or requiring root.

**Acceptance Scenarios**:

1. **Given** a standard unprivileged Linux user, **When** they run the Linux installer (directly or via the `curl` entry point), **Then** `dnsctl` and the four command links (`dns-on`, `dns-off`, `dns-set`, `dns-status`) are installed into `~/.local/bin` without requesting root privileges.
2. **Given** `~/.local/bin` is not yet in the user's `PATH`, **When** installation finishes, **Then** the user is clearly informed (or their shell profile is updated cleanly) so the commands are immediately discoverable in new terminal sessions.
3. **Given** `dnsctl` is installed in `~/.local/bin`, **When** the user runs `dns-on`, `dns-off`, `dns-set`, or `dns-status`, **Then** all commands work identically to before (`dns-status` without elevation; mutating commands elevating only when applying system DNS changes).

---

### User Story 2 - Clean User-Local Uninstallation (Priority: P2)

A Linux user wants to uninstall `dnsctl` from their `.local` directory cleanly, restoring original DNS if active and removing all user-local files.

**Why this priority**: Ensures symmetric lifecycle management without leaving orphaned links or active custom DNS behind.

**Independent Test**: Run the Linux uninstaller while custom DNS is active and verify `dns-off` restores original DNS first and all `~/.local/bin` tool files/links are removed cleanly.

**Acceptance Scenarios**:

1. **Given** `dnsctl` is installed in `~/.local/bin` and custom DNS is active, **When** the user runs the uninstaller, **Then** `dns-off` runs first to restore original DNS and all `dnsctl` files/links in `~/.local/bin` are removed.

---

### Edge Cases

- What happens if `~/.local/bin` does not exist yet on the user's machine? The installer creates it automatically with standard user permissions.
- What happens if `~/.local/bin` is not in the user's `PATH`? The installer detects this and prints a clear one-line instruction (or appends it cleanly if appropriate) so the user knows why a new terminal or `PATH` update is needed.
- What happens if an older installation already exists in `/usr/local/bin`? Uninstalling or documentation notes how to remove the legacy system-wide copy if present.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The Linux installer MUST install `dnsctl` and its four command links (`dns-on`, `dns-off`, `dns-set`, `dns-status`) into the user's `~/.local/bin` directory instead of `/usr/local/bin`.
- **FR-002**: The Linux installer MUST NOT require root/elevation privileges to install the executable and command links into `~/.local/bin`.
- **FR-003**: Mutating commands (`dns-on`, `dns-off`, `dns-set`) MUST continue to elevate only at runtime when modifying system-wide DNS settings, while `dns-status` continues to run without elevation.
- **FR-004**: The Linux installer MUST check whether `~/.local/bin` is on `PATH` and inform the user clearly if it is missing.
- **FR-005**: The Linux uninstaller MUST restore original DNS first (via `dns-off`) and remove the installed files from `~/.local/bin`.
- **FR-006**: Existing isolated mock-root/mock-home tests MUST be updated to verify user-local installation and uninstallation without touching host user files.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A non-root Linux user can install `dnsctl` into `~/.local/bin` in under 5 seconds with zero root prompts during installation.
- **SC-002**: 100% of existing DNS switching, rollback, locking, and status behaviors continue to pass all isolated tests after switching the install location to `~/.local/bin`.

## Assumptions

- System-wide DNS changes on Linux still require elevated privileges at runtime (`sudo`) because system resolver configuration is root-owned.
- System-wide configuration (`/etc/dnsctl.conf`) or user-local configuration can be used; by default, only the binary/symlink installation path moves from `/usr/local/bin` to `~/.local/bin` to keep runtime behavior simple and consistent.
