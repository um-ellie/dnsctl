**English** | [فارسی](linux.fa.md) | [← Back to README](../README.md)

# dnsctl — Linux Detailed Guide

This document describes the exact behavior of `dnsctl` on Linux based strictly on `install`, `linux/install.sh`, `linux/uninstall.sh`, and `linux/bin/dnsctl`.

## 1. Components

| Component | Role |
| --- | --- |
| `install` | Polyglot launcher: when run on `Linux`, either runs local `linux/install.sh` or downloads `linux/install.sh` + `linux/bin/dnsctl` via `curl` into a temporary directory (`mktemp -d`), executes `install.sh`, and cleans up on exit. |
| `linux/install.sh` | Installs `dnsctl` (`0755`) into `~/.local/bin` (or `$DNSCTL_BIN_DIR`) and creates symlinks `dns-on`, `dns-off`, `dns-set`, and `dns-status`. Prints a `PATH` hint if `$BIN_DIR` is not in `$PATH`. |
| `linux/bin/dnsctl` | Main Bash CLI (`set -euo pipefail`). Detects command via `basename "$0"` (symlink) or first positional argument. |
| `linux/uninstall.sh` | Checks `dns-status`; if `Custom DNS : on`, runs `dns-off`, removes binaries/symlinks from `$BIN_DIR`, and deletes `/etc/dnsctl.conf`, `/run/dnsctl.lock`, and `/run/dnsctl.resolved.state` (using `sudo` if needed). |

## 2. Step-by-Step Behavior

### Installation & Updating
1. Creates `$DNSCTL_BIN_DIR` (default: `$HOME/.local/bin`).
2. Copies `linux/bin/dnsctl` to `$BIN_DIR/dnsctl` with mode `0755`.
3. Creates/updates symlinks `dns-on`, `dns-off`, `dns-set`, and `dns-status` pointing to `dnsctl`.
4. Updating is identical to reinstalling: running `install` or `./linux/install.sh` overwrites `$BIN_DIR/dnsctl` and refreshes symlinks without touching `/etc/dnsctl.conf`.

### Backend Detection Order
`detect_backend()` checks managers in strict priority order:
1. **`openresolv`**: `resolvconf` exists in `PATH`, its resolved target (`readlink -f`) does not contain `resolvectl`, and either the binary contains `openresolv` or `/etc/resolvconf.conf` exists.
2. **`NetworkManager`**: `nmcli` exists in `PATH` and `nmcli -t -f RUNNING general` outputs `running`.
3. **`systemd-resolved`**: `resolvectl` exists in `PATH` and `resolvectl status` exits `0`.

### `dns-set [--no-verify] <server|preset> [server...]`
1. Elevates via `sudo -- "$0" "$@"` if `id -u` is non-zero, then acquires an exclusive non-blocking `flock` on `/run/dnsctl.lock`.
2. Validates arguments: accepts a single preset name (`cloudflare`, `google`, `quad9`) or one or more valid IPv4/IPv6 addresses (including IPv4-mapped IPv6 such as `::ffff:1.1.1.1`).
3. Checks if a backend is active and `dnsctl` is currently enabled (`backend_status`).
   - If **active**: snapshots current `PREV_ACTIVE` / `PREV_SERVERS`, applies the new servers, and runs `verify_lookup` (unless `--no-verify` is passed). On failure or signal, rolls back to previous DNS.
   - If **inactive**: skips applying to the OS.
4. Atomically writes `SERVERS="..."` to `/etc/dnsctl.conf` (`0644`, `0:0` when root). If writing `/etc/dnsctl.conf` fails after applying DNS, rolls back the active DNS change and exits `10`.

### `dns-on [--no-verify]`
1. Elevates via `sudo` if non-root and acquires `flock` on `/run/dnsctl.lock`.
2. Detects backend (exits `3` if none found).
3. Reads `/etc/dnsctl.conf` (missing, unreadable, or malformed files are ignored and fall back to `cloudflare`: `1.1.1.1 1.0.0.1`).
4. Snapshots current active `dnsctl` servers (if any), applies target servers to the backend, and runs `verify_lookup`:
   - Unless `--no-verify` is set, retries up to 3 times (`0.2s`, `0.5s` progressive backoff, `1s` timeout per attempt).
   - Uses `resolvectl query "$TEST_DOMAIN"` (when `systemd-resolved` and `DNSCTL_ROOT` is empty), `dig +time=1 +tries=1 @"$server" "$TEST_DOMAIN"` (when `dig` is installed and `DNSCTL_ROOT` is empty), or `getent hosts "$TEST_DOMAIN"`.
   - On apply failure (exit `7`), lookup failure (exit `8`), or `INT`/`TERM`/`HUP` signal (exit `9`), rolls back to the exact prior state.

### `dns-off`
1. Elevates via `sudo` if non-root and acquires `flock` on `/run/dnsctl.lock`.
2. Detects backend. If `dnsctl` is not active (`backend_status` is false), prints `Custom DNS is already off` and exits `0` (idempotent).
3. Removes `dnsctl`'s entry from the active backend (`resolvconf -d dnsctl`, removing `/etc/NetworkManager/conf.d/99-dnsctl.conf` + `nmcli general reload conf`, or `resolvectl revert <iface>` + removing `/run/dnsctl.resolved.state`).

### `dns-status` & `dnsctl presets`
- `dns-status`: Does **not** require root or `flock`. Prints 4 lines: `Custom DNS` (`on`/`off`), `Servers` (parsed from `/etc/resolv.conf` or backend state), `Manager` (`openresolv`, `NetworkManager`, `systemd-resolved`, or `unknown`), and `Lookup` (`ok`/`failed` via `timeout 3 getent hosts "$TEST_DOMAIN"`).
- `dnsctl presets`: Does **not** require root. Prints `cloudflare`, `google`, and `quad9` with their IP addresses.

## 3. Environment Variables & Flags

| Name | Default | Purpose |
| --- | --- | --- |
| `DNSCTL_BIN_DIR` | `$HOME/.local/bin` | Target install/uninstall directory for `install.sh` / `uninstall.sh`. |
| `DNSCTL_TEST_DOMAIN` | `example.com` | Domain used by lookup verification (`dns-on`, `dns-set`, `dns-status`). |
| `DNSCTL_ROOT` | *(empty)* | Root prefix override for isolated testing (prefixes `/etc`, `/run`, `/usr/sbin`, `/sbin`). |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | Base URL used by `install` when downloading remotely. |
| `--no-verify` | *(off)* | Skips DNS lookup verification on `dns-on` and `dns-set`. |

## 4. Files & Directories Touched

| Path | Action | Purpose | When It Happens |
| --- | --- | --- | --- |
| `~/.local/bin` (`$DNSCTL_BIN_DIR`) | Create (if missing) | Holds `dnsctl` binary and command symlinks | `linux/install.sh` |
| `~/.local/bin/dnsctl` | Create / Overwrite (`0755`) / Delete | Main executable script | Created/updated on install; deleted on `uninstall.sh` |
| `~/.local/bin/dns-on`, `dns-off`, `dns-set`, `dns-status` | Create / Overwrite (symlink) / Delete | Command shortcuts pointing to `dnsctl` | Created on install; deleted on `uninstall.sh` |
| `/tmp/tmp.*` (`mktemp -d`) | Create / Delete | Temporary download folder for remote `install` | Remote `curl \| bash` install; deleted on script exit |
| `/run/dnsctl.lock` | Create (`0600`) / Lock / Delete | Prevents concurrent `dns-on`/`dns-off`/`dns-set` execution | Every mutating command; deleted by `uninstall.sh` |
| `/etc/dnsctl.conf` | Create / Read / Overwrite (`0644`) / Delete | Persists `SERVERS="..."` configuration | Written on `dns-set`; read on `dns-on`; deleted on `uninstall.sh` |
| `/etc/dnsctl.conf.<XXXXXX>` | Create (`0644`) / Rename / Delete | Atomic write staging temp file | During `write_atomic`; renamed to target or cleaned on exit/signal |
| `/etc/NetworkManager/conf.d/99-dnsctl.conf` | Create / Read / Overwrite (`0644`) / Delete | NetworkManager `[global-dns-domain-*]` drop-in | Created/updated on `dns-on`/`dns-set` (NM); deleted on `dns-off` or rollback |
| `/run/resolvconf/interfaces/dnsctl` | Create / Read / Delete (via `resolvconf`) | `openresolv` interface DNS record | Managed by `resolvconf -a/-d dnsctl` |
| `/run/dnsctl.resolved.state` | Create / Read / Delete (`0644`) | Stores `INTERFACE` and `SERVERS` for `systemd-resolved` | Created on `dns-on`/`dns-set`; deleted on `dns-off` or rollback |
| `/etc/resolv.conf` | Read | Reads active `nameserver` entries for `dns-status` (modified indirectly by backend) | `dns-status` |

## 5. OS Changes & Privilege Requirements

- **Root / `sudo` required**: `dns-on`, `dns-off`, `dns-set` (auto-elevate via `sudo`), and `uninstall.sh` when deleting `/etc/dnsctl.conf` if `/etc` is not writable by the current user.
- **No root required**: `linux/install.sh` (installs to `~/.local/bin`), `dns-status`, `dnsctl presets`, and `--help`.
- **Services & System Settings**: No systemd units or daemons are created or enabled. Only runtime/config DNS entries are passed to `resolvconf`, `nmcli general reload conf`, or `resolvectl dns` / `resolvectl revert`.
- **Shell / PATH**: `linux/install.sh` does **not** edit shell rc files; it only prints a reminder if `~/.local/bin` is not in `$PATH`.

## 6. Reboot Persistence, Backups & Manual Reversion

- **Does NOT persist across reboot**:
  - `openresolv` state (`/run/resolvconf/interfaces/dnsctl`)
  - `systemd-resolved` per-link DNS (`resolvectl dns` and `/run/dnsctl.resolved.state`)
  - Lock file (`/run/dnsctl.lock`)
- **DOES persist across reboot**:
  - `/etc/dnsctl.conf` (stores your saved server list; does **not** auto-apply on boot).
  - `/etc/NetworkManager/conf.d/99-dnsctl.conf` (when using `NetworkManager`, this drop-in persists across reboots until `dns-off` is run).
- **Backups & Rollback**: During a single command, `dnsctl` snapshots prior active `dnsctl` servers in memory (`PREV_ACTIVE`, `PREV_SERVERS`) and restores them on failure or signal. It does not overwrite unrelated `resolvconf` interfaces or unrelated NetworkManager `conf.d` files.
- **Manual Reversion** (if `dns-off` cannot run):
  - `openresolv`: `sudo resolvconf -d dnsctl`
  - `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dnsctl.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dnsctl.resolved.state`

## 7. Troubleshooting (Exit Codes)

| Exit Code | Error Message / Cause | Resolution |
| --- | --- | --- |
| `1` | `Unknown option...` or `Unknown command...` | Check syntax with `dnsctl --help` or `<command> --help`. |
| `2` | `Root privileges required and sudo is not installed.` | Run as `root` or install `sudo`. |
| `3` | `No supported DNS manager found...` | Ensure `openresolv`, running `NetworkManager`, or active `systemd-resolved` is installed and running. |
| `4` | `Invalid DNS IP address or unknown preset...` | Use `cloudflare`, `google`, `quad9`, or valid IPv4/IPv6 addresses (no hostnames or leading-zero octets like `01.1.1.1`). |
| `5` | `No DNS servers specified...` | Pass at least one preset or IP address to `dns-set`. |
| `6` | `Another dnsctl command is already running.` | Wait for the other `dnsctl` process to finish, or check `/run/dnsctl.lock`. |
| `7` | `Failed to apply/restore DNS via <backend>` | Check backend health (`nmcli general`, `resolvectl status`, or `resolvconf`). |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | Target DNS servers could not resolve `DNSCTL_TEST_DOMAIN`. Verify network/DNS reachability, set `DNSCTL_TEST_DOMAIN`, or pass `--no-verify`. |
| `9` | `Interrupted by signal; previous DNS preserved.` | Command received `SIGINT`, `SIGTERM`, or `SIGHUP`; rollback ran automatically. |
| `10` | `Failed to write config file` or lock creation failure | Check disk space and permissions on `/etc` and `/run`. |
