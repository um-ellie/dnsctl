# Feature Specification: Minimal Safe dnsctl Refactor

**Feature Branch**: `002-minimal-safe-dnsctl`

**Created**: 2026-11-29

**Status**: Draft

**Input**: User description: "Refactor the existing "dnsctl" project into a minimal, ultra-light, and very safe version. Keep the four commands (dns-on, dns-off, dns-set, dns-status) but remove everything that is not essential. Simplicity and safety beat features."

## Clarifications

### Session 2026-11-29

- Q: What is the target script size and code-style priority for `bin/dnsctl`? → A: ~250 lines at most, prioritizing readability and safety over line count (no code golfing or dense one-liners; short, clear functions with brief comments).
- Q: How should `dnsctl` handle interface detection, `-y`/`--yes`, and runtime lock permissions? → A: `dnsctl` removes all interface detection and confirmation prompts (`dns-on` applies directly without `-y`/`--yes`; `dns-status` prints 4 lines). Users can call `dns-off` or `dns-on` from any external network hook. The runtime lock file is secured with mode `0600` so unprivileged local users cannot hold `flock` on it.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Safe Temporary DNS Switching with Exact Rollback (Priority: P1)

A single Debian 13 (KDE) workstation user wants to enable custom system-wide DNS with `dns-on` and cleanly restore the machine's original DNS with `dns-off`. Custom DNS is intentionally temporary and resets naturally on reboot. Whenever a DNS change is applied, the system verifies name resolution (retrying briefly to allow the resolver change to settle) and, if verification or application fails—or if the operation is interrupted—automatically restores the exact prior DNS state (whether DNS was previously off or active with earlier servers A before attempting servers B).

**Why this priority**: Safe, reversible switching with guaranteed rollback to the exact prior state is the primary value of the refactor and fixes the existing defect where prior active servers were not restored on failure.

**Independent Test**: Enable custom DNS with saved or default servers, confirm resolution succeeds, induce a failing server change from both "off" and "already on with servers A" states, and verify that exact prior state is restored; run `dns-off` repeatedly and confirm idempotent restoration without touching unrelated configuration.

**Acceptance Scenarios**:

1. **Given** custom DNS is off and saved servers exist in the configuration file, **When** the user runs `dns-on`, **Then** the saved servers are applied via the detected DNS manager, lookup verification passes, and a single concise confirmation line naming the active servers and manager is printed.
2. **Given** custom DNS is off and no servers are saved (or the configuration file is missing, empty, unreadable, or malformed), **When** the user runs `dns-on`, **Then** the tool falls back to the `cloudflare` built-in preset instead of failing, applies it safely, and prints a single concise confirmation line.
3. **Given** custom DNS is active, **When** the user runs `dns-off`, **Then** only `dnsctl`'s own override entry is removed, original system DNS is restored, and one concise confirmation line is printed.
4. **Given** custom DNS is already off (or `dns-on` was never run), **When** the user runs `dns-off`, **Then** the command completes idempotently without error, leaves all non-`dnsctl` DNS settings untouched, and prints a single concise status line.
5. **Given** custom DNS is already active with servers A and the user applies servers B (for example via `dns-set` while active) whose post-change lookup fails across retries, **When** rollback triggers, **Then** servers A are reapplied and active DNS plus saved configuration match the exact state prior to the failed command, with a one-line rollback error.
6. **Given** custom DNS was off and `dns-on` fails during apply or lookup verification, **When** rollback triggers, **Then** `dnsctl`'s override entry is removed so original DNS is active again, and a one-line error is printed.
7. **Given** an apply operation is interrupted mid-execution by a user signal (such as Ctrl+C), **When** cleanup runs, **Then** temporary files are removed, no half-applied DNS state remains, and the prior DNS state is preserved/restored with a distinct error message and exit code.

---

### User Story 2 - Server Configuration with Built-in Presets (Priority: P1)

The user wants to configure custom IPv4 and/or IPv6 DNS servers or select one of three built-in presets (`cloudflare`, `google`, `quad9`) using `dns-set`. Every address is validated before saving atomically to the configuration file, and if custom DNS is currently active, the new servers are applied immediately with lookup verification and automatic rollback on failure.

**Why this priority**: Configuring valid servers and presets safely—without custom preset bloat—is essential for selecting resolvers and switching safely while active.

**Independent Test**: Run `dns-set` with valid IPv4/IPv6 addresses, each built-in preset, invalid addresses, unknown preset names, and no arguments, both while DNS is off and while DNS is on (including simulated lookup failure).

**Acceptance Scenarios**:

1. **Given** custom DNS is off, **When** the user runs `dns-set` with one or more valid IPv4/IPv6 addresses or a built-in preset (`cloudflare`, `google`, `quad9`), **Then** the resolved server list is atomically written to `/etc/dnsctl.conf` (mode `0644`, root-owned) and remains inactive until `dns-on`.
2. **Given** custom DNS is active with servers A, **When** the user runs `dns-set` with valid servers B (or a built-in preset), **Then** servers B are applied immediately and verified with the retryable lookup check; on success `/etc/dnsctl.conf` is updated atomically, and on failure servers A and the previous `/etc/dnsctl.conf` are preserved.
3. **Given** the user passes an invalid IP address, an unknown preset name, or no server arguments to `dns-set`, **When** input validation runs, **Then** the command fails immediately with a clear one-line error message and distinct exit code without modifying `/etc/dnsctl.conf` or active DNS.
4. **Given** the user passes removed custom-preset options (`--save`, `--delete`) or removed persistence flags (`--persist`) or commands (`boot-sync`), **When** the command runs, **Then** it is rejected as an unknown option/command with a short usage line and distinct exit code.

---

### User Story 3 - Non-Root Status Overview (Priority: P2)

The user wants `dns-status` to run without root privileges and show a compact 4-line overview (custom DNS state, active servers, detected DNS manager, and lookup result).

**Why this priority**: Visibility without root privileges lets the user verify active DNS behavior at a glance without elevation prompts.

**Independent Test**: Run `dns-status` as an unprivileged user with custom DNS off and on, and verify it prints 4 concise lines accurately without requesting root privileges.

**Acceptance Scenarios**:

1. **Given** an unprivileged user runs `dns-status`, **When** custom DNS is off, **Then** the command succeeds without requesting elevation and prints 4 short lines covering state (`off`), active servers, detected DNS manager, and lookup result.
2. **Given** an unprivileged user runs `dns-status`, **When** custom DNS is on, **Then** the command succeeds without requesting elevation and prints 4 short lines covering state (`on`), active custom servers, detected DNS manager, and lookup result.

---

### User Story 4 - Concurrency Locking, Privilege Elevation, and Help (Priority: P2)

Two `dnsctl` commands must never mutate system DNS or configuration concurrently; a system runtime lock prevents overlapping executions and fails immediately with a clear message if already locked. Commands requiring root privileges automatically elevate via `sudo` (or fail cleanly if `sudo` is unavailable), and every command supports `-h`/`--help` with a brief 2-3 line usage summary.

**Why this priority**: Concurrency protection, clean elevation, and minimal self-documentation prevent race conditions and silent failures on a real workstation.

**Independent Test**: Hold the runtime lock externally and invoke mutating commands to verify immediate rejection; invoke mutating commands as non-root with and without `sudo` available; run `-h`/`--help` on all commands.

**Acceptance Scenarios**:

1. **Given** another `dnsctl` operation currently holds the runtime lock, **When** a second mutating command runs, **Then** it fails immediately with a clear one-line lock-held error message and distinct exit code without altering DNS or config.
2. **Given** a non-root user runs `dns-on`, `dns-off`, or `dns-set` when `sudo` is present, **When** the command starts, **Then** it re-invokes itself via `sudo` to acquire root privileges; if `sudo` is absent, it exits with a clear one-line error message and distinct exit code.
3. **Given** any command (`dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`) is invoked with `-h` or `--help`, **When** help is printed, **Then** a concise 2-3 line English usage text is displayed without needing root privileges or acquiring the DNS lock.

---

### User Story 5 - Minimal Installation, Removal, and Isolated Mock-Root Tests (Priority: P3)

The user wants minimal `install.sh` and `uninstall.sh` scripts, a concise `README.md`, and a self-contained test suite that runs exclusively against a mock root directory via one simple root-override variable without touching the real host system or leaving systemd units/extra artifacts behind.

**Why this priority**: Bare-minimum installation, clean uninstallation, and isolated regression tests ensure maintainability and safe verification without production test bloat.

**Independent Test**: Run `install.sh` and `uninstall.sh` against a temporary mock root directory; run the test script and static linter and verify zero host changes and full test coverage of all safety scenarios.

**Acceptance Scenarios**:

1. **Given** a clean target root directory, **When** `install.sh` runs, **Then** it copies `bin/dnsctl`, creates only the 4 command symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`), and creates the default `/etc/dnsctl.conf` (`0644`), without installing any systemd service or bash completion.
2. **Given** `dnsctl` is installed (even with custom DNS active), **When** `uninstall.sh` runs, **Then** it runs `dns-off` first to restore original DNS and removes the script, the 4 symlinks, and the configuration file.
3. **Given** a developer runs the test script against a mock root directory, **When** all tests execute, **Then** valid/invalid IPs, on/off idempotency, rollback to previous servers, missing/corrupt config recovery, and lock contention are verified without modifying any real system files.

---

### Edge Cases

- **Missing, empty, unreadable, or malformed config file**: `dns-on`, `dns-off`, `dns-set`, and `dns-status` recover cleanly using built-in defaults (e.g., `cloudflare` for `dns-on` when no valid servers are present) and never crash or abort DNS restoration.
- **Transient DNS propagation delay after apply**: If the first lookup immediately after applying new servers fails because the manager is still reloading, up to 3 verification attempts with a 1-second wait between attempts prevent false rollbacks while still rolling back reliably if all attempts fail.
- **Supported manager failure mid-command**: If `resolvconf` or `nmcli` returns a non-zero status during apply or reload, the tool treats it as an apply failure, rolls back to the exact previous DNS state, and exits with a distinct error code.
- **No supported DNS manager installed or running**: When neither `openresolv` nor `NetworkManager` is available, `dns-on` and `dns-off` fail cleanly with a distinct exit code and clear one-line message; `dns-status` still runs without crashing and reports `unknown` manager.
- **Backend detection precedence**: `openresolv` (using dedicated interface name `dnsctl`) is always checked before `NetworkManager` (using a `global-dns` drop-in file plus configuration reload), and commands print which manager was used.
- **Unknown command or invalid flag**: Passing an unrecognized command or option prints a one-line error plus short usage and exits with a distinct exit code without touching DNS or configuration.
- **Stale or unowned DNS configuration**: `dns-off` removes only `dnsctl`'s dedicated `openresolv` interface (`dnsctl`) or its own `NetworkManager` drop-in file and never deletes or alters unrelated network interfaces, resolv.conf files, or other drop-ins.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST consist of a single readable Bash script (`bin/dnsctl`, targeting ~250 lines at most, prioritizing readability and safety over line count with no code golfing, no dense one-liners, and short clear functions with brief comments), with no dependencies beyond a default Debian 13 KDE installation plus `openresolv` or `NetworkManager`, and MUST pass `shellcheck` with zero warnings.
- **FR-002**: System MUST expose four commands via symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`) and MUST NOT include `systemd` service files, `boot-sync`, `--persist`, custom preset management (`--save`, `--delete`), bash tab completion, or multiple test-only environment hooks beyond a single mock-root override variable (`DNSCTL_ROOT`).
- **FR-003**: `dns-on` MUST apply the servers configured in `/etc/dnsctl.conf`; if `/etc/dnsctl.conf` is missing, empty, unreadable, malformed, or has no servers saved, `dns-on` MUST default to the `cloudflare` built-in preset (`1.1.1.1 1.0.0.1`) instead of failing, and MUST print one concise line on success naming the active servers and backend used.
- **FR-004**: `dns-off` MUST be safe and idempotent, removing only `dnsctl`'s own DNS entry (`dnsctl` interface for `openresolv` or `dnsctl`'s drop-in file for `NetworkManager`) to restore original DNS, never modifying unrelated DNS configuration, and printing one concise line on success.
- **FR-005**: `dns-set <server|preset> [server...]` MUST support only the three built-in presets (`cloudflare`, `google`, `quad9`) and explicit IPv4/IPv6 addresses, validate every address strictly, write `/etc/dnsctl.conf` atomically (temporary file in `/etc`, mode `0644`, owned by `root`), and immediately apply and verify the new servers if custom DNS is currently active.
- **FR-006**: `dns-status` MUST execute without root privileges and output 4 short lines showing state (`Custom DNS`), active servers (`Servers`), detected manager (`Manager`), and test lookup result (`Lookup`).
- **FR-007**: Backend detection MUST check `openresolv` first (adding via `resolvconf -m 0 -x -a dnsctl`) and `NetworkManager` second (`global-dns` drop-in file plus `nmcli general reload conf`), and mutating operations MUST report which backend was used.
- **FR-008**: After applying DNS changes in `dns-on` or active `dns-set`, the system MUST verify name resolution using `timeout 3 getent hosts example.com` with up to 3 attempts separated by a 1-second wait; if all attempts fail (or if the backend apply command fails), it MUST automatically restore the exact previous state—reapplying prior servers A if DNS was previously on with A, or removing `dnsctl`'s entry if DNS was previously off, and preserving previous saved configuration.
- **FR-009**: Mutating operations MUST acquire an exclusive non-blocking `flock` on a lock file under `/run` (or `${DNSCTL_ROOT}/run`) created and maintained with mode `0600` so concurrent commands cannot overlap and unprivileged local users cannot acquire `flock` on it, failing immediately with a clear one-line message and distinct exit code if the lock is already held.
- **FR-010**: The script MUST enforce `set -euo pipefail`, quote all variable expansions, avoid `eval`, and install signal/exit `trap` handlers to clean up temporary files and prevent partial/half-applied state on Ctrl+C or termination signals.
- **FR-011**: Mutating commands MUST automatically elevate privileges via `sudo` when invoked as non-root (failing cleanly if `sudo` is unavailable).
- **FR-012**: Every command MUST support `-h`/`--help` with a concise 2-3 line English help message, and every error condition MUST produce a single calm one-line English error message to stderr with a distinct non-zero exit code covering:
  - Not root and no `sudo` available
  - No supported DNS manager found
  - Invalid IP address, unknown preset, or no servers given
  - Lookup verification failure and rollback
  - Runtime lock already held
  - `resolvconf` or `nmcli` command failure
  - Interrupted by signal (e.g., SIGINT/SIGTERM)
  - Unknown command or option (with short usage)
- **FR-013**: Missing, empty, unreadable, or malformed `/etc/dnsctl.conf` MUST be handled gracefully by falling back to safe defaults without crashing.
- **FR-014**: `install.sh` MUST only copy `bin/dnsctl`, create the 4 symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`), and create `/etc/dnsctl.conf`; `uninstall.sh` MUST run `dns-off` first and remove only those installed files.
- **FR-015**: All code, comments, messages, and documentation MUST be in English, and a small automated test script MUST verify valid/invalid IPs, on/off idempotency, rollback to previous servers, missing/corrupt config recovery, unprivileged `dns-status`, `0600` lock file permissions, and lock contention using only the mock-root override variable without touching the real system.

### Key Entities *(include if feature involves data)*

- **Configuration File (`/etc/dnsctl.conf`)**: Small root-owned (`0644`) key-value file holding the saved `SERVERS` list; atomically replaced on `dns-set` and safely defaulted when missing, empty, unreadable, or malformed.
- **Built-in Presets**: Fixed immutable mappings for `cloudflare` (`1.1.1.1 1.0.0.1`), `google` (`8.8.8.8 8.8.4.4`), and `quad9` (`9.9.9.9 149.112.112.112`).
- **Active Override State**: Temporary runtime state managed exclusively through either `openresolv` interface `dnsctl` or the `NetworkManager` global-dns drop-in file, representing whether custom DNS is active and which servers are applied for exact rollback.
- **Runtime Lock File**: Lock file in `/run` preventing concurrent mutating `dnsctl` invocations.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `bin/dnsctl` stays concise, readable, and auditable at ~250 lines at most (short clear functions with brief comments, no dense one-liners or code golfing), passes `shellcheck` with 0 warnings/errors, and requires 0 packages beyond a default Debian 13 KDE install plus `openresolv` or `NetworkManager`.
- **SC-002**: 100% of failure modes during `dns-on` or active `dns-set` (apply command failure, 3-retry lookup failure, or interrupt signal) restore the exact pre-command DNS state (either off or prior active servers A) without leaving broken DNS or leftover temporary files.
- **SC-003**: Running `dns-on` with missing, empty, unreadable, or malformed config falls back to `cloudflare` and succeeds without crashing, while `dns-off` leaves non-`dnsctl` DNS settings completely untouched across repeated invocations.
- **SC-004**: Concurrent mutating invocations are blocked immediately by the runtime lock with a distinct exit code and one-line message, and every distinct error category produces a distinct non-zero exit code and one-line English diagnostic.
- **SC-005**: `dns-status` executes without root privileges and outputs 4 concise lines (`Custom DNS`, `Servers`, `Manager`, `Lookup`).
- **SC-006**: The mock-root test suite passes 100% of test cases (valid/invalid IPs, on/off idempotency, rollback to previous servers, missing/corrupt config recovery, unprivileged `dns-status`, `0600` lock file permissions, and lock contention) with zero modifications to the host OS.

## Assumptions

- Built-in preset IP addresses remain `cloudflare` (`1.1.1.1 1.0.0.1`), `google` (`8.8.8.8 8.8.4.4`), and `quad9` (`9.9.9.9 149.112.112.112`).
- `dnsctl` is strictly focused on DNS management; users needing coordination with external network hooks can call `dns-off` or `dns-on` directly from those hooks.
- Test execution uses one mock-root override variable (`DNSCTL_ROOT`) for filesystem paths plus standard `PATH` prepending of mock binaries (`resolvconf`, `nmcli`, `getent`, `flock`, `sudo`, etc.), eliminating `DNSCTL_SYSFS_NET`, `DNSCTL_TEST_DOMAIN`, `DNSCTL_TEST_ELEVATE`, and `DNSCTL_LIB_ONLY` from production code.
- Debian 13 (Trixie) KDE default tools include Bash 5, coreutils (`mv`, `chmod`, `chown`, `mktemp`, `timeout`), `util-linux` (`flock`), and `libc-bin` (`getent`).
