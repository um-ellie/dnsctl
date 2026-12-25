**English** | [فارسی](linux.fa.md) | [← Back to README](../README.md)

# dns — Linux Detailed Guide

This document describes the exact behavior of `dns` on Linux, derived strictly from `install`, `uninstall`, `linux/install.sh`, `linux/uninstall.sh`, and `linux/bin/dns`.

## 1. Components

| Component | Role |
| --- | --- |
| `install` | Linux-only installer launcher: runs local `linux/install.sh` if present, or downloads `linux/install.sh` and `linux/bin/dns` via `curl` into a temporary directory (`mktemp -d`), executes `install.sh`, and removes the temporary directory on exit. Rejects non-Linux systems with exit code `1`. |
| `linux/install.sh` | Installs only `$DNS_BIN_DIR/dns` (`0755`, default `~/.local/bin/dns`) with zero legacy symlinks. Prints exact installed paths, the Home config path, a `PATH` reminder if needed, and warnings if legacy `dnsctl`/`dns-*` files exist. Never edits shell rc files or DNS settings. |
| `linux/bin/dns` | Single Bash 4+ CLI (`set -euo pipefail`) dispatching subcommands `on`, `off`, `set`, `status`, `presets`, `uninstall`, and `help` (no `basename "$0"` symlink dispatch). |
| `uninstall` | Linux-only uninstaller launcher matching `install`: runs local `linux/uninstall.sh` if present, or downloads **only** `linux/uninstall.sh` via `curl` into a temporary directory (`mktemp -d`), executes it (forwarding flags like `--dry-run`), and cleans up on exit. Rejects non-Linux systems with exit code `1`. |
| `linux/uninstall.sh` | 100% self-contained uninstaller (never relies on `~/.local/bin/dns` existing or working). Reverts and reloads/reverts active `openresolv`, `NetworkManager`, and `systemd-resolved` overrides (new and legacy), removes all app files, temp leftovers, and legacy artifacts, removes empty `$CONFIG_DIR` via `rmdir`, supports `--dry-run`, verifies complete cleanliness afterward, and exits `1` with manual recovery commands if anything remains. |

## 2. Step-by-Step Behavior

### Installation & Updating
1. Creates `$DNS_BIN_DIR` (default: `$HOME/.local/bin`).
2. Installs `linux/bin/dns` to `$BIN_DIR/dns` with mode `0755`.
3. Does **not** create `dnsctl`, `dns-on`, `dns-off`, `dns-set`, or `dns-status` symlinks.
4. Updating is identical to reinstalling: overwrites `$BIN_DIR/dns` without touching your personal config in `~/.config/dns/config`.
5. Prints `[OK]`/`[INFO]`/`[WARN]` lines confirming no shell startup files or system DNS settings were modified, plus warnings if legacy files are present.

### Home-First Config & Safe `sudo` Resolution
- Persistent personal DNS configuration lives at `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config` (dir mode `0700`, file mode `0600`).
- Zero persistent app configuration files are written in `/etc`.
- When running elevated via `sudo` (`id -u` is `0` and `SUDO_USER` is set and not `root`), `dns` and `linux/uninstall.sh` resolve the invoking user's Home directory via `getent passwd "$SUDO_USER"` (validating it is an absolute existing directory) instead of using `/root`.
- When writing `config`, `dns` refuses symlinks at either `$CONFIG_DIR` or `$CONFIG_FILE` (exit `10`) and preserves the invoking user's `UID:GID` ownership when elevated.

### Backend Detection Order
`detect_backend()` checks DNS managers in strict priority order (appending `${ROOT}/usr/sbin:${ROOT}/sbin` to `PATH`):
1. **`openresolv`**: `resolvconf` exists in `PATH`, its resolved target (`readlink -f`) does not contain `resolvectl`, and either the binary contains `openresolv` or `/etc/resolvconf.conf` exists.
2. **`NetworkManager`**: `nmcli` exists in `PATH` and `nmcli -t -f RUNNING general` outputs `running`.
3. **`systemd-resolved`**: `resolvectl` exists in `PATH` and `resolvectl status` exits `0`.

### `dns set [--no-verify] <ip|preset> [ip...]`
1. Validates input: either one built-in preset (`cloudflare`, `google`, `quad9`) or one or more valid IPv4/IPv6 addresses (including IPv4-mapped IPv6 such as `::ffff:1.1.1.1`). Rejects leading-zero IPv4 octets (e.g., `01.1.1.1`), malformed IPv6, and hostnames before touching any file.
2. If custom DNS is **inactive**: writes `SERVERS="..."` atomically to `$CONFIG_FILE` (`0600` in `0700` dir) **without** `sudo` or locking, and prints `[OK]`/`[SKIP]`.
3. If custom DNS is **active**: elevates via `sudo`, acquires `flock` on `/run/dns.lock` (`0600`), snapshots previous active servers, arms rollback, applies the new servers, verifies lookup via `DNS_TEST_DOMAIN` (unless `--no-verify`), and updates `$CONFIG_FILE` while rollback remains armed. If writing `$CONFIG_FILE` fails (including symlink refusal) or a signal arrives, rolls back to the previous DNS state.
4. Prints a non-blocking `[WARN]` hint if any saved IP is private/loopback (`10.x`, `172.16-31.x`, `192.168.x`, `127.x`, `169.254.x`, `100.64-127.x`, `::1`, `fc`/`fd`, `fe80:`) reminding you of `--no-verify` and `DNS_TEST_DOMAIN`.

### `dns on [--no-verify]`
1. Rejects positional arguments (exit `1`).
2. Reads `$CONFIG_FILE`. If no valid personal DNS servers are saved, refuses immediately (exit `5`, **zero** `sudo` prompt, **zero** fallback to third-party public presets) and instructs you to run `dns set <ip> [ip...]` first.
3. Elevates via `sudo` if non-root, acquires `flock` on `/run/dns.lock`, re-reads the invoking user's `$CONFIG_FILE`, detects backend (exit `3` if none), applies servers, and runs `verify_lookup`:
   - Unless `--no-verify`, retries up to 3 times (`0.2s`, `0.5s` backoff, `1s` timeout per attempt).
   - Uses `resolvectl query "$TEST_DOMAIN"` (when `systemd-resolved` and `DNS_ROOT` is empty) or `getent hosts "$TEST_DOMAIN"`.
   - On apply failure (`7`), lookup failure (`8`), or signal `INT`/`TERM`/`HUP` (`9`), rolls back to the exact prior state and prints clearly whether previous DNS was restored.
4. Prints `[OK]` lines showing enabled servers, manager, previous servers, active override path, config path, and lookup result.

### `dns off`
1. Elevates via `sudo` if non-root and acquires `flock` on `/run/dns.lock`.
2. Detects backend. If neither a new (`dns`) nor a legacy (`dnsctl`) override is active, prints `[SKIP] Custom DNS is already off` and exits `0` (idempotent).
3. Removes active override(s) and reloads/reverts the manager immediately (`resolvconf -d dns` / `dnsctl`, removing `99-dns.conf` / `99-dnsctl.conf` + `nmcli general reload conf`, or `resolvectl revert <iface>` + removing `/run/dns.resolved.state` / `/run/dnsctl.resolved.state`).

### `dns status [--fast]` & `dns presets`
- `dns status [--fast]`: Read-only, no `sudo`, no lock. Prints 6 lines: `Custom DNS`, `Servers`, `Saved`, `Config`, `Manager`, `Lookup` (`ok`/`failed`/`skipped`). Warns if legacy `/etc/dnsctl.conf` or a legacy `dnsctl` override exists.
- `dns presets`: Read-only, no `sudo`. Lists optional built-in presets (`cloudflare`, `google`, `quad9`) and their IPs.

### Uninstallation (`dns uninstall`, `./uninstall`, `curl ... | bash`)
Both `linux/uninstall.sh` and `dns uninstall` implement the exact same self-contained flow (supporting `--dry-run`):
1. **Reverts `openresolv`**: Removes active interfaces `dns` and legacy `dnsctl` via `resolvconf -d`.
2. **Reverts `NetworkManager`**: Deletes `99-dns.conf`, legacy `99-dnsctl.conf`, and `*.??????` atomic temp leftovers; runs `nmcli general reload conf` if NetworkManager is running (or prints `[WARN]` if stopped).
3. **Reverts `systemd-resolved`**: Reads `INTERFACE=...` from `/run/dns.resolved.state` and legacy `/run/dnsctl.resolved.state`, runs `resolvectl revert <iface>`, and deletes the state files and `*.??????` leftovers.
4. **Deletes runtime & legacy files**: `/run/dns.lock`, `/run/dnsctl.lock`, `/etc/dnsctl.conf`, and `/etc/dnsctl.conf.??????`.
5. **Deletes binaries & legacy shortcuts**: `$BIN_DIR/{dns,dnsctl,dns-on,dns-off,dns-set,dns-status}` (including broken symlinks).
6. **Deletes Home config**: `$CONFIG_DIR/config` and `$CONFIG_DIR/config.??????`; runs `rmdir "$CONFIG_DIR"` only if empty (unrelated user files are preserved with `[SKIP]`).
7. **Verifies cleanliness**: Re-checks every path and active backend state. Prints `[OK] Verified: ...` (or `[SKIP] Nothing to remove...`) and exits `0` only if 100% clean; otherwise lists every remaining item with exact manual recovery commands and exits `1`.

## 3. Environment Variables & Flags

| Name | Default | Purpose |
| --- | --- | --- |
| `DNS_BIN_DIR` | `$HOME/.local/bin` | Target install/uninstall directory |
| `DNS_CONFIG_DIR` | `${XDG_CONFIG_HOME:-$HOME/.config}/dns` | Per-user configuration directory in Home |
| `DNS_TEST_DOMAIN` | `example.com` | Domain used by lookup verification (`dns on`, `dns set`, `dns status`) |
| `DNS_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | Base URL for remote `install` and `uninstall` |
| `DNS_ROOT` | *(empty)* | Root prefix override for isolated testing (`/etc`, `/run`, `/usr/sbin`, `/sbin`) |
| `--no-verify` | *(off)* | Skips lookup verification on `dns on` and `dns set` |
| `--fast` | *(off)* | Skips the `1s` lookup probe in `dns status` |
| `--dry-run` | *(off)* | Previews every uninstall action with `[DRY-RUN]` without changing anything |

## 4. Files & Directories Touched

| Path | Action | Purpose | When It Happens |
| --- | --- | --- | --- |
| `~/.local/bin/dns` (`$DNS_BIN_DIR/dns`) | Create (`0755`) / Delete | Single executable CLI | Created on install; deleted on uninstall |
| `~/.config/dns` (`$DNS_CONFIG_DIR`) | Create (`0700`) / `rmdir` if empty | Per-user config directory | Created on `dns set`; removed on uninstall if empty |
| `~/.config/dns/config` | Create / Overwrite (`0600`) / Delete | Personal `SERVERS="..."` config | Written on `dns set`; read on `dns on`/`status`; deleted on uninstall |
| `~/.config/dns/config.??????` | Create / Rename / Delete | Atomic write temp file | During `dns set`; swept by uninstall |
| `/tmp/tmp.*` (`mktemp -d`) | Create / Delete | Remote download workspace | Remote `curl \| bash` install/uninstall; deleted on exit |
| `/run/dns.lock` | Create (`0600`) / Lock / Delete | Transient concurrency lock | Mutating commands; deleted on uninstall |
| `/etc/NetworkManager/conf.d/99-dns.conf` | Create (`0644`) / Delete | Transient NM drop-in | Only while `dns on` (NM); deleted on `dns off`, rollback, uninstall |
| `/run/resolvconf/interfaces/dns` | Create / Delete (via `resolvconf`) | Transient `openresolv` entry | Only while `dns on` (`openresolv`); deleted on `dns off`, rollback, uninstall |
| `/run/dns.resolved.state` | Create (`0644`) / Delete | Transient `systemd-resolved` state | Only while `dns on` (`systemd-resolved`); deleted on `dns off`, rollback, uninstall |
| `/etc/resolv.conf` | Read | Active nameservers for `dns status` | `dns status` |
| Legacy paths (`dnsctl`, `dns-*`, `/etc/dnsctl.conf*`, `99-dnsctl.conf*`, `/run/dnsctl.*`) | Detect / Delete | Cleanup from prior `dnsctl` versions | Uninstall only (never created by `dns`) |

## 5. OS Changes & Privilege Requirements

- **No `root` / `sudo` required**: `install`, `linux/install.sh`, `dns set` (when custom DNS is off), `dns status`, `dns presets`, `dns help`, `dns on` when unset (refuses before elevating), and `--dry-run` on local user files.
- **`root` / `sudo` required**: `dns on`, `dns off`, `dns set` (when custom DNS is active), and uninstall reversion/removal of system-level overrides, locks, or legacy `/etc` files.
- **Services & Shell**: Zero systemd units, zero cron jobs, zero daemons, zero edits to shell rc files.

## 6. Reboot Persistence & Manual Reversion

- **Does NOT persist across reboot**: `openresolv` interface (`dns`), `systemd-resolved` per-link DNS (`resolvectl dns` and `/run/dns.resolved.state`), and `/run/dns.lock`.
- **DOES persist across reboot**: `~/.config/dns/config` (never auto-applied on boot), and `/etc/NetworkManager/conf.d/99-dns.conf` (when `NetworkManager` is active, until `dns off` or uninstall).
- **Manual reversion** (if automated reversion cannot run):
  - `openresolv`: `sudo resolvconf -d dns` (legacy: `sudo resolvconf -d dnsctl`)
  - `NetworkManager`: `sudo rm -f /etc/NetworkManager/conf.d/99-dns.conf /etc/NetworkManager/conf.d/99-dnsctl.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dns.resolved.state /run/dnsctl.resolved.state`

## 7. Troubleshooting (Exit Codes)

| Exit Code | Cause | Resolution |
| --- | --- | --- |
| `1` | Invalid command/option, non-Linux OS, or incomplete uninstall | Check `dns help`, or follow the manual recovery commands printed by uninstall. |
| `2` | Root privileges required and `sudo` unavailable | Run as `root` or install `sudo`. |
| `3` | No supported DNS manager found | Ensure `openresolv`, running `NetworkManager`, or active `systemd-resolved` is available. |
| `4` | Invalid DNS IP address or unknown preset | Pass valid IPv4/IPv6 (no hostnames or leading-zero octets like `01.1.1.1`) or a preset from `dns presets`. |
| `5` | Missing servers or no personal DNS configured yet | Run `dns set <ip> [ip...]` before `dns on`. |
| `6` | Another `dns` command holds `/run/dns.lock` | Wait for the concurrent command to finish. |
| `7` | DNS manager apply/revert failed | Check `nmcli general`, `resolvectl status`, or `resolvconf`. |
| `8` | DNS lookup verification failed (rolled back) | Check connectivity, set `DNS_TEST_DOMAIN`, or pass `--no-verify` for private/offline networks. |
| `9` | Interrupted by signal (`INT`/`TERM`/`HUP`) | Automatic rollback ran; verify with `dns status`. |
| `10` | Config/lock I/O failure or refused symlink target | Check disk space, permissions, and ensure `~/.config/dns/config` is not a symlink. |
