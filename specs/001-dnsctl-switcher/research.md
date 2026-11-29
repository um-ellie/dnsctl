# Research & Technical Decisions: dnsctl

**Feature**: `001-dnsctl-switcher` | **Date**: 2026-11-29

## 1. Script Architecture & Entrypoint Dispatch

- **Decision**: Implement as a single Bash script (`bin/dnsctl`) installed at `/usr/local/bin/dnsctl`, with four symlinks (`/usr/local/bin/dns-on`, `/usr/local/bin/dns-off`, `/usr/local/bin/dns-set`, `/usr/local/bin/dns-status`) pointing to `dnsctl`.
- **Rationale**: Keeps the entire tool in one readable file (~250–300 lines) with zero runtime packaging overhead. Inspecting `basename "$0"` lets a single script serve both `dns-on` and `dnsctl on` identically.
- **Alternatives considered**:
  - Four separate scripts + shared library in `/usr/local/lib/dnsctl/`: Rejected because splitting across multiple installed files complicates maintenance and increases installation footprint without benefit.
  - Wrapper shell scripts calling `/usr/local/bin/dnsctl`: Symlinks are simpler, atomic, and clean up identically in `uninstall.sh`.

## 2. DNS Backend Detection & Abstraction

- **Decision**: Detect the active DNS manager in strict priority order:
  1. **openresolv**: Check `command -v resolvconf` exists, the resolved binary is not a symlink to `resolvectl` (which indicates `systemd-resolved`'s compatibility shim rather than `openresolv`), and it matches `openresolv` (e.g., `/etc/resolvconf.conf` exists or the `resolvconf` script contains `openresolv`).
  2. **NetworkManager**: Check `command -v nmcli` exists and NetworkManager is running (`nmcli -t -f RUNNING general` equals `running`, or mock state in test mode).
  Expose a uniform three-function interface: `backend_apply <servers...>`, `backend_remove`, and `backend_status`.
- **Rationale**: Matches Debian 13 (Trixie) KDE defaults (NetworkManager is standard on KDE; openresolv is common in manual `resolvconf` setups). Checking that `resolvconf` is genuinely `openresolv` prevents misdetecting `systemd-resolved`'s `resolvconf` compatibility wrapper.
- **Alternatives considered**:
  - Direct writes to `/etc/resolv.conf`: Rejected because NetworkManager and openresolv overwrite `/etc/resolv.conf` on network events, causing fighting and broken DNS after DHCP changes.
  - Supporting `systemd-resolved` (`resolvectl`) as a third backend: Out of scope per project constraints (only openresolv and NetworkManager are targeted).

## 3. Backend Apply & Remove Mechanics

- **Decision**:
  - **openresolv**:
    - `backend_apply`: Pipe `nameserver <ip>` lines into `resolvconf -m 0 -x -a dnsctl`.
    - `backend_remove`: Run `resolvconf -d dnsctl` (ignore not-found on idempotent off).
    - `backend_status`: Active if `resolvconf -l dnsctl` outputs records (or `/run/resolvconf/interfaces/dnsctl` exists).
  - **NetworkManager**:
    - `backend_apply`: Write `/etc/NetworkManager/conf.d/99-dnsctl.conf` with `[global-dns-domain-*]` and comma-separated `servers=...`, then run `nmcli general reload conf`.
    - `backend_remove`: Remove `/etc/NetworkManager/conf.d/99-dnsctl.conf` if present and run `nmcli general reload conf`.
    - `backend_status`: Active if `/etc/NetworkManager/conf.d/99-dnsctl.conf` exists.
- **Rationale**:
  - Using dedicated interface name `dnsctl` with `-m 0 -x` in openresolv gives custom DNS top priority while leaving other interface records untouched when `dnsctl` is removed.
  - Using `/etc/NetworkManager/conf.d/99-dnsctl.conf` with `[global-dns-domain-*]` applies DNS globally across connections without mutating individual NetworkManager connection profiles, making removal clean and exact.

## 4. Persistence Across Reboots (`--persist`)

- **Decision**:
  - `PERSIST=no` by default; `dns-on --persist` (or `-p`) sets `PERSIST=yes` in `/etc/dnsctl.conf`, while `dns-on` without the flag sets `PERSIST=no`, and `dns-off` sets `PERSIST=no`.
  - Install a tiny `systemd` oneshot unit (`/etc/systemd/system/dnsctl.service`) in `install.sh` (when `systemctl` is available) that runs `/usr/local/bin/dnsctl boot-sync` at boot:
    - If `PERSIST=yes` and `SERVERS` is configured, re-apply custom DNS silently.
    - If `PERSIST=no`, ensure any leftover `/etc/NetworkManager/conf.d/99-dnsctl.conf` from a pre-reboot NetworkManager session is removed cleanly.
- **Rationale**:
  - `openresolv` stores interface records in `/run/resolvconf/` (tmpfs), which disappears on reboot; `NetworkManager` stores `/etc/NetworkManager/conf.d/99-dnsctl.conf` on disk, which persists unless cleared. A single 9-line `dnsctl.service` makes `--persist` semantics identical and reliable on both backends.
  - In environments without systemd (e.g., unit tests or containers), `dnsctl` operates normally without requiring `systemctl`.

## 5. Configuration Format & Validation

- **Decision**:
  - Store settings in `/etc/dnsctl.conf` using simple `KEY=VALUE` lines (`SERVERS="..."`, `PERSIST=no`, `PRESET_<name>="..."`).
  - Parse `/etc/dnsctl.conf` safely line-by-line with `IFS='=' read -r` (never `source`-ing untrusted/arbitrary shell statements) and write updates atomically via `mktemp` + `mv`.
  - Validate IPv4 addresses via pure Bash regex + octet range checks (`0..255`, no leading zeros) and IPv6 addresses via pure Bash hextet/compression validation (`::` at most once, valid 1–4 hex digit groups, total groups <= 8).
- **Rationale**:
  - Pure Bash validation avoids external dependencies and prevents hostnames from passing validation (unlike `getent ahosts`, which resolves hostnames).
  - Line-by-line parsing prevents accidental code execution if `/etc/dnsctl.conf` is hand-edited by the user.

## 6. Post-Change Verification

- **Decision**:
  - Verify DNS resolution after `dns-on` or active `dns-set` using `timeout 2 getent hosts example.com >/dev/null 2>&1` (configurable domain/timeout/command override for mock tests). On failure, automatically invoke rollback (`backend_remove` for `dns-on`; restore prior `SERVERS` and `backend_apply` for active `dns-set`).
- **Rationale**:
  - `timeout 2 getent hosts example.com` uses only `coreutils` and `libc-bin` (default on Debian 13), finishes in milliseconds when healthy, and bounds worst-case failure delay to 2 seconds.

## 7. Privilege Elevation

- **Decision**: Parse `--help`/`-h` before privilege checks; for mutating commands (`on`, `off`, `set`), if `id -u` is non-zero and `DNSCTL_ROOT` is unset, re-exec using `sudo -- "$0" "$@"` (or `pkexec` if `sudo` is unavailable and a graphical session exists). `dns-status` runs without elevation.
- **Rationale**: Running `dns-status` unprivileged avoids unnecessary password prompts for read-only diagnostics, while mutating commands elevate automatically with preserved arguments and exit status.

## 8. Testing Strategy

- **Decision**: Provide `tests/test_dnsctl.sh` in plain POSIX/Bash (no `bats` installation required on a fresh Debian 13 host) using a temporary mock root directory (`DNSCTL_ROOT`), mock `PATH` shims (`resolvconf`, `nmcli`, `getent`), and `DNSCTL_TEST_DOMAIN` test hooks.
- **Rationale**: Plain Bash test runner runs immediately on any Debian 13 machine with zero extra test dependencies while exercising real config parsing, IP validation, backend switching, and rollback behavior without touching `/etc` or live networking.
