**English** | [فارسی](linux.fa.md) | [← Back to README](../README.md)

# dnsctl — Linux Detailed Guide

This document describes the exact behavior of `dnsctl` on Linux, derived strictly from `install`, `linux/install.sh`, `linux/uninstall.sh`, and `linux/bin/dnsctl`.

## 1. Components

| Component | Role |
| --- | --- |
| `install` | Linux-only installer: when run on `Linux`, runs local `linux/install.sh` if present, or downloads `linux/install.sh` and `linux/bin/dnsctl` via `curl` into a temporary directory (`mktemp -d`), executes `install.sh`, and removes the temporary directory on exit. Rejects all non-Linux operating systems with exit code `1`. |
| `linux/install.sh` | Installs `dnsctl` (`0755`) into `~/.local/bin` (or `$DNSCTL_BIN_DIR`) and creates symlinks `dns-on`, `dns-off`, `dns-set`, and `dns-status` pointing to `dnsctl`. Prints a `PATH` reminder if `$BIN_DIR` is not in `$PATH`. |
| `linux/bin/dnsctl` | Main Bash CLI (`set -euo pipefail`). Dispatches via `basename "$0"` (symlink) or first positional argument. |
| `linux/uninstall.sh` | Runs `dnsctl _purge` when `$BIN_DIR/dnsctl` is executable (disabling custom DNS and removing config/runtime files), deletes `$BIN_DIR` binaries/symlinks, or falls back to removing leftover config/runtime files directly if `dnsctl` is absent. |

## 2. Step-by-Step Behavior

### Installation & Updating
1. Creates `$DNSCTL_BIN_DIR` (default: `$HOME/.local/bin`).
2. Installs `linux/bin/dnsctl` to `$BIN_DIR/dnsctl` with mode `0755`.
3. Creates/updates symlinks `dns-on`, `dns-off`, `dns-set`, and `dns-status` pointing to `dnsctl`.
4. Updating is identical to reinstalling: running `install` or `./linux/install.sh` overwrites `$BIN_DIR/dnsctl` and refreshes symlinks without modifying `/etc/dnsctl.conf`.

### Backend Detection Order
`detect_backend()` checks managers in strict priority order (appending `${ROOT}/usr/sbin:${ROOT}/sbin` to `PATH`):
1. **`openresolv`**: `resolvconf` exists in `PATH`, its resolved target (`readlink -f`) does not contain `resolvectl`, and either the binary contains `openresolv` or `/etc/resolvconf.conf` exists.
2. **`NetworkManager`**: `nmcli` exists in `PATH` and `nmcli -t -f RUNNING general` outputs `running`.
3. **`systemd-resolved`**: `resolvectl` exists in `PATH` and `resolvectl status` exits `0`.

### `dns-set [--no-verify] <server|preset> [server...]`
1. Elevates via `sudo -- "$0" "$@"` if `id -u` is non-zero, then acquires an exclusive non-blocking `flock` on `/run/dnsctl.lock` (mode `0600`).
2. Validates arguments: accepts a single preset name (`cloudflare`, `google`, `quad9`) or one or more valid IPv4/IPv6 addresses (including IPv4-mapped IPv6 such as `::ffff:1.1.1.1`). Rejects leading-zero IPv4 octets (e.g., `01.1.1.1`) and hostnames.
3. Checks if a backend is active and `dnsctl` is currently enabled (`backend_status`).
   - If **active**: snapshots `PREV_ACTIVE` / `PREV_SERVERS`, arms rollback (`ROLLBACK_ARMED=1`), applies the new servers, and runs `verify_lookup` (unless `--no-verify` is passed). For `systemd-resolved`, if the active default-route interface (`ip route show default` / `ip -6 route show default`) changed since activation, it reverts the old interface first.
   - If **inactive**: skips applying to the OS.
4. Keeps `ROLLBACK_ARMED=1` while atomically writing `SERVERS="..."` to `/etc/dnsctl.conf` (`0644`, `0:0` when root). If writing `/etc/dnsctl.conf` fails or a signal (`INT`/`TERM`/`HUP`) arrives during the write, it rolls back the active DNS change and exits (`10` on write failure, `9` on signal).

### `dns-on [--no-verify]`
1. Rejects any positional arguments (exits `1` with a reminder to run `dns-set` first).
2. Elevates via `sudo` if non-root and acquires `flock` on `/run/dnsctl.lock`.
3. Detects backend (exits `3` if none found).
4. Reads `/etc/dnsctl.conf` (missing, unreadable, or malformed files are ignored and fall back to `cloudflare`: `1.1.1.1 1.0.0.1`).
5. Snapshots current active `dnsctl` servers (if any), applies target servers to the backend, and runs `verify_lookup`:
   - Unless `--no-verify` is set, retries up to 3 times (`0.2s`, `0.5s` backoff, `1s` timeout per attempt).
   - Probes through the active system resolver: `resolvectl query "$TEST_DOMAIN"` (when `systemd-resolved` and `DNSCTL_ROOT` is empty) or `getent hosts "$TEST_DOMAIN"`.
   - On apply failure (exit `7`), lookup failure (exit `8`), or `INT`/`TERM`/`HUP` signal (exit `9`), rolls back to the exact prior state.

### `dns-off`
1. Elevates via `sudo` if non-root and acquires `flock` on `/run/dnsctl.lock`.
2. Detects backend. If `dnsctl` is not active (`backend_status` is false), prints `Custom DNS is already off` and exits `0` (idempotent).
3. Removes `dnsctl`'s entry from the active backend (`resolvconf -d dnsctl`, removing `/etc/NetworkManager/conf.d/99-dnsctl.conf` + `nmcli general reload conf`, or `resolvectl revert <iface>` + removing `/run/dnsctl.resolved.state`).

### `dns-status [--fast]` & `dnsctl presets`
- `dns-status [--fast]`: Does **not** require root or `flock`. Prints 5 lines:
  1. `Custom DNS` (`on` / `off`)
  2. `Servers` (parsed from `/etc/resolv.conf`, falling back to `backend_active_servers` when `on`, or `none`)
  3. `Saved` (from `/etc/dnsctl.conf` or `none`)
  4. `Manager` (`openresolv`, `NetworkManager`, `systemd-resolved`, or `unknown`)
  5. `Lookup` (`ok` / `failed` via `timeout 1 getent hosts "$TEST_DOMAIN"`, or `skipped` when `--fast` is passed)
- `dnsctl presets`: Does **not** require root. Prints `cloudflare`, `google`, and `quad9` with their IP addresses.

### Uninstallation (`linux/uninstall.sh`)
1. If `$BIN_DIR/dnsctl` is executable, runs `"$BIN_DIR/dnsctl" _purge` (which elevates if needed, acquires the lock, disables custom DNS if active, and removes `/etc/dnsctl.conf`, `/run/dnsctl.lock`, `/run/dnsctl.resolved.state`, and `/etc/NetworkManager/conf.d/99-dnsctl.conf`).
2. Otherwise (if `dnsctl` is already missing), removes those 4 files directly (using `sudo` if the parent directory is not writable).
3. Removes `$BIN_DIR/dnsctl`, `dns-on`, `dns-off`, `dns-set`, and `dns-status`.

## 3. Environment Variables & Flags

| Name | Default | Purpose |
| --- | --- | --- |
| `DNSCTL_BIN_DIR` | `$HOME/.local/bin` | Target install/uninstall directory for `install.sh` / `uninstall.sh`. |
| `DNSCTL_TEST_DOMAIN` | `example.com` | Domain used by lookup verification (`dns-on`, `dns-set`, `dns-status`). |
| `DNSCTL_ROOT` | *(empty)* | Root prefix override for isolated testing (prefixes `/etc`, `/run`, `/usr/sbin`, `/sbin`). |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | Base URL used by `install` for remote downloads. |
| `--no-verify` | *(off)* | Skips DNS lookup verification on `dns-on` and `dns-set`. |
| `--fast` | *(off)* | Skips the `1s` lookup probe in `dns-status` (`Lookup     : skipped`). |

## 4. Files & Directories Touched

| Path | Action | Purpose | When It Happens |
| --- | --- | --- | --- |
| `~/.local/bin` (`$DNSCTL_BIN_DIR`) | Create (if missing) | Holds `dnsctl` binary and command symlinks | `linux/install.sh` |
| `~/.local/bin/dnsctl` | Create / Overwrite (`0755`) / Delete | Main executable script | Created/updated on install; deleted on `uninstall.sh` |
| `~/.local/bin/dns-on`, `dns-off`, `dns-set`, `dns-status` | Create / Overwrite (symlink) / Delete | Command shortcuts pointing to `dnsctl` | Created on install; deleted on `uninstall.sh` |
| `/tmp/tmp.*` (`mktemp -d`) | Create / Delete | Temporary download folder for remote `install` | Remote `curl \| bash` install; deleted on script exit |
| `/run/dnsctl.lock` | Create (`0600`) / Lock / Delete | Prevents concurrent mutating commands | `dns-on`, `dns-off`, `dns-set`, `_purge`; deleted on `uninstall.sh` |
| `/etc/dnsctl.conf` | Create / Read / Overwrite (`0644`) / Delete | Persists `SERVERS="..."` configuration | Written on `dns-set`; read on `dns-on`, `dns-status`; deleted on `uninstall.sh` |
| `/etc/dnsctl.conf.<XXXXXX>` (and `*.XXXXXX` for atomic writes) | Create (`0644`) / Rename / Delete | Atomic write staging temp file | During `write_atomic`; renamed to target or cleaned on exit/signal |
| `/etc/NetworkManager/conf.d/99-dnsctl.conf` | Create / Read / Overwrite (`0644`) / Delete | NetworkManager `[global-dns-domain-*]` drop-in | Created/updated on `dns-on`/`dns-set` (NM); deleted on `dns-off`, rollback, or `uninstall.sh` |
| `/run/resolvconf/interfaces/dnsctl` | Create / Read / Delete (via `resolvconf`) | `openresolv` interface DNS record | Managed by `resolvconf -m 0 -x -a dnsctl` / `resolvconf -d dnsctl` |
| `/run/dnsctl.resolved.state` | Create / Read / Delete (`0644`) | Stores `INTERFACE` and `SERVERS` for `systemd-resolved` | Created on `dns-on`/`dns-set`; deleted on `dns-off`, rollback, or `uninstall.sh` |
| `/etc/resolv.conf` | Read | Reads active `nameserver` entries for `dns-status` (updated indirectly by backend) | `dns-status` |

## 5. OS Changes & Privilege Requirements

- **Root / `sudo` required**: `dns-on`, `dns-off`, `dns-set`, and `dnsctl _purge` (all auto-elevate via `sudo`), plus `uninstall.sh` fallback removal if `/etc` or `/run` is not writable.
- **No root required**: `linux/install.sh` (installs to `~/.local/bin`), `dns-status`, `dnsctl presets`, and `--help`.
- **Services & System Settings**: No systemd units, cron jobs, or background daemons are created. Only DNS entries are applied via `resolvconf`, `nmcli general reload conf`, or `resolvectl dns` / `resolvectl revert`.
- **Shell / PATH**: `linux/install.sh` does **not** edit shell rc files; it only prints a reminder if `$BIN_DIR` is not in `$PATH`.

## 6. Reboot Persistence, Backups & Manual Reversion

- **Does NOT persist across reboot**:
  - `openresolv` interface state (`/run/resolvconf/interfaces/dnsctl`)
  - `systemd-resolved` per-link DNS (`resolvectl dns` and `/run/dnsctl.resolved.state`)
  - Lock file (`/run/dnsctl.lock`)
- **DOES persist across reboot**:
  - `/etc/dnsctl.conf` (stores your saved server list; does **not** auto-apply on boot).
  - `/etc/NetworkManager/conf.d/99-dnsctl.conf` (when using `NetworkManager`, this drop-in persists across reboots until `dns-off` or `uninstall.sh` is run).
- **Backups & Rollback**: During a single mutation, `dnsctl` snapshots prior active `dnsctl` servers in memory (`PREV_ACTIVE`, `PREV_SERVERS`) and restores them on backend failure, lookup failure, config write failure, or signal interruption. Unrelated `resolvconf` interfaces and unrelated NetworkManager `conf.d` files are never touched.
- **Manual Reversion** (if `dns-off` cannot run):
  - `openresolv`: `sudo resolvconf -d dnsctl`
  - `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dnsctl.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dnsctl.resolved.state`

## 7. Troubleshooting (Exit Codes)

| Exit Code | Error Message / Cause | Resolution |
| --- | --- | --- |
| `1` | `Unknown option...` or `Unknown command...` | Check syntax with `dnsctl --help` or `<command> --help` (pass servers to `dns-set`, not `dns-on`). |
| `2` | `Root privileges required and sudo is not installed.` | Run as `root` or install `sudo`. |
| `3` | `No supported DNS manager found...` | Ensure `openresolv`, running `NetworkManager`, or active `systemd-resolved` is installed and running. |
| `4` | `Invalid DNS IP address or unknown preset...` | Use `cloudflare`, `google`, `quad9`, or valid IPv4/IPv6 addresses (no hostnames or leading-zero octets like `01.1.1.1`). |
| `5` | `No DNS servers specified...` | Pass at least one preset or IP address to `dns-set`. |
| `6` | `Another dnsctl command is already running.` | Wait for the concurrent `dnsctl` process holding `/run/dnsctl.lock` to finish. |
| `7` | `Failed to apply/restore DNS via <backend>` | Check backend health (`nmcli general`, `resolvectl status`, or `resolvconf`). |
| `8` | `DNS lookup check failed (<domain>); rolled back...` | Target DNS could not resolve `DNSCTL_TEST_DOMAIN` through the system resolver. Check connectivity, set `DNSCTL_TEST_DOMAIN`, or pass `--no-verify`. |
| `9` | `Interrupted by signal; previous DNS preserved.` | Command received `SIGINT`, `SIGTERM`, or `SIGHUP`; rollback ran automatically. |
| `10` | `Failed to write config file` or lock failure | Check disk space and permissions on `/etc` and `/run`. |
