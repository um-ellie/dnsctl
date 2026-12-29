**English** | [فارسی](linux.fa.md) | [← Back to README](../README.md)

# dns — Linux Detailed Guide

This document describes the exact behavior of `dns` on Linux, derived strictly from `install`, `uninstall`, `linux/install.sh`, `linux/uninstall.sh`, and `linux/bin/dns`.

## 1. Components

| Component | Role |
| --- | --- |
| `install` | Linux-only installer launcher: runs local `linux/install.sh` if present, or downloads `linux/install.sh` and `linux/bin/dns` via `curl -fsSL` from the pinned release tag (`v1.0.2`, overridable via `DNS_BASE_URL`) into a temporary directory (`mktemp -d`), verifies each downloaded file is non-empty and passes `bash -n` before executing anything, runs `install.sh`, and removes the temporary directory on exit. Rejects non-Linux systems with exit code `1`. |
| `linux/install.sh` | Installs only `$DNS_BIN_DIR/dns` (`0755`, default `~/.local/bin/dns`). Prints exact installed paths, the Home config path, and a `PATH` reminder if needed. Never edits shell rc files or DNS settings. |
| `linux/bin/dns` | Single Bash 4+ CLI (`set -euo pipefail`) and single source of truth for all runtime and uninstall behavior, dispatching subcommands `on`, `off`, `set`, `status`, `presets`, `uninstall`, and `help`. |
| `uninstall` | Linux-only uninstaller launcher: runs local `linux/bin/dns uninstall` if present, or downloads `linux/bin/dns` via `curl -fsSL` from the pinned release tag (`v1.0.2`, overridable via `DNS_BASE_URL`) into a temporary directory (`mktemp -d`), verifies the download is non-empty and passes `bash -n` before executing anything, runs `dns uninstall` (forwarding flags like `--dry-run`), and removes the temporary directory on exit. Works even if `~/.local/bin/dns` has already been deleted. Rejects non-Linux systems with exit code `1`. |
| `linux/uninstall.sh` | Thin local wrapper delegating directly to `linux/bin/dns uninstall "$@"`. Contains zero duplicated uninstall logic. |

## 2. Step-by-Step Behavior

### Installation & Updating
1. Creates `$DNS_BIN_DIR` (default: `$HOME/.local/bin`).
2. Installs `linux/bin/dns` to `$BIN_DIR/dns` with mode `0755`.
3. Updating is identical to reinstalling: overwrites `$BIN_DIR/dns` without touching your personal config in `~/.config/dns/config`.
4. Prints `[OK]`/`[INFO]`/`[WARN]` lines confirming no shell startup files or system DNS settings were modified.

### Home-First Config & Safe `sudo` Resolution
- Persistent personal DNS configuration lives at `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config` (dir mode `0700`, file mode `0600`).
- Zero persistent app configuration files are written in `/etc`.
- When running elevated via `sudo` (`id -u` is `0` and `SUDO_USER` is set and not `root`), `dns` resolves the invoking user's Home directory via `getent passwd "$SUDO_USER"` (validating it is an absolute existing directory) instead of using `/root`.
- When writing `config`, `dns` refuses symlinks at either `$CONFIG_DIR` or `$CONFIG_FILE` (exit `10`) and preserves the invoking user's `UID:GID` ownership when elevated.

### Backend Detection Order
`detect_backend()` checks DNS managers in strict priority order (appending `${ROOT}/usr/sbin:${ROOT}/sbin` to `PATH`):
1. **`openresolv`**: `resolvconf` exists in `PATH`, its resolved target (`readlink -f`) does not contain `resolvectl`, and either the binary contains `openresolv` or `/etc/resolvconf.conf` exists.
2. **`NetworkManager`**: `nmcli` exists in `PATH` and `nmcli -t -f RUNNING general` outputs `running`.
3. **`systemd-resolved`**: `resolvectl` exists in `PATH` and `resolvectl status` exits `0`.

### `dns set [--no-verify] <ip|preset> [ip...]`
1. Validates input: either one built-in preset (`cloudflare`, `google`, `quad9`) or one or more valid IPv4/IPv6 addresses (including IPv4-mapped IPv6 such as `::ffff:1.1.1.1`). Rejects leading-zero IPv4 octets (e.g., `01.1.1.1`), malformed IPv6, and hostnames before touching any file.
2. If custom DNS is **inactive**: writes `SERVERS="..."` atomically to `$CONFIG_FILE` (`0600` in `0700` dir) **without** `sudo` or locking, and prints `[OK]`/`[SKIP]`.
3. If custom DNS is **active**: elevates via `sudo`, acquires the system lock (`flock` on the root-owned `/run/dnsctl` directory, mode `0700`), snapshots previous active servers, arms rollback, applies the new servers, verifies lookup via `DNS_TEST_DOMAIN` (unless `--no-verify`), and updates `$CONFIG_FILE` while rollback remains armed. If writing `$CONFIG_FILE` fails (including symlink refusal) or a signal arrives, rolls back to the previous DNS state.
4. Prints a non-blocking `[WARN]` hint if any saved IP is private/loopback (`10.x`, `172.16-31.x`, `192.168.x`, `127.x`, `169.254.x`, `100.64-127.x`, `::1`, `fc`/`fd`, `fe80:`) reminding you of `--no-verify` and `DNS_TEST_DOMAIN`.

### `dns on [--no-verify]`
1. Rejects positional arguments (exit `1`).
2. Reads `$CONFIG_FILE`. If no valid personal DNS servers are saved, refuses immediately (exit `5`, **zero** `sudo` prompt, **zero** fallback to third-party public presets) and instructs you to run `dns set <ip> [ip...]` first.
3. Elevates via `sudo` if non-root (forwarding only set variables from `DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, and `DNS_ROOT`), acquires the system lock (`flock` on the root-owned `/run/dnsctl` directory, mode `0700`), re-reads the invoking user's `$CONFIG_FILE`, detects backend (exit `3` if none), applies servers, and runs lookup verification:
   - Unless `--no-verify`, retries up to 3 times (`0.2s`, `0.5s` backoff, `3s` timeout per attempt).
   - When `dig` is available, queries each configured server directly (`dig +time=3 +tries=1 @<server>`) and succeeds if at least one answers.
   - When `dig` is unavailable, falls back to system lookup (`resolvectl query "$TEST_DOMAIN"` when `systemd-resolved` and `DNS_ROOT` is empty, otherwise `getent hosts "$TEST_DOMAIN"`) and explicitly notes that the check is `indirect`.
   - On apply failure (`7`), lookup failure (`8`), or signal `INT`/`TERM`/`HUP` (`9`), rolls back to the exact prior state and honestly reports whether nothing changed, previous DNS was restored, or rollback failed (with a manual recovery command).
4. Prints `[OK]` lines showing enabled servers, manager, previous servers, active override path, config path, and lookup result.

### `dns off`
1. Elevates via `sudo` if non-root and acquires the system lock (`flock` on the root-owned `/run/dnsctl` directory, mode `0700`).
2. Inspects **all** supported managers (`openresolv`, `NetworkManager`, `systemd-resolved`) for active overrides (including any old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf`). If none are active, prints `[SKIP] Custom DNS is already off` and exits `0` (idempotent).
3. Removes every active override found and reloads/reverts each manager immediately, reporting which manager(s) were cleared. A managed override whose servers are corrupt/unparseable is still removed (this is the escape hatch when DNS is broken), with a warning that it cannot be restored on rollback. In `systemd-resolved` mode, restores the saved prior link settings (`PREV_DNS`, `PREV_DOMAINS`, `PREV_DEFAULT_ROUTE`); if exact restoration was not captured or fails, reports that honestly, exits `7`, and prints manual recovery command(s).

### `dns status [--fast]`, `dns presets`, `dns profiles`, `dns completion`, `dns --version`
- `dns status [--fast]`: Read-only, no `sudo`, no lock. Inspects all supported managers for active overrides. Filters out `systemd-resolved` local stub addresses (`127.0.0.53`, `127.0.0.54`) so `Servers` shows real upstream servers. Warns with `[WARN] DNS drift detected! Expected: ... | Actual: ...` if the live servers match neither the saved default nor any saved profile (so editing the override file itself is caught, while an active profile does not false-alarm), or if `resolv.conf` diverges from the active override (never modifies anything). Prints an `[INFO]` note when an ephemeral NetworkManager override is active under `/run/NetworkManager/conf.d` (does not survive reboot). Prints 6 lines: `Custom DNS`, `Servers`, `Saved`, `Config`, `Manager` (lists active manager(s) when on), `Lookup` (`ok`/`failed`/`skipped`, appending `(indirect)` when `dig` is unavailable).
- `dns profiles [list|rm <name>]`: Lists or removes named profiles stored as `PROFILE_<name>="..."` alongside `SERVERS="..."` in `$CONFIG_FILE` (preserving existing config without data loss). Profile names must match `^[A-Za-z][A-Za-z0-9_-]*$` and cannot clash with presets (`cloudflare`, `google`, `quad9`).
- `dns completion bash`: Prints the Bash tab completion script (installed user-locally to `${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/dns` by `linux/install.sh` and removed on uninstall; zero edits to shell rc files).
- `dns --version` / `-V`: Prints `dns v1.0.2` (matching the release tag).

### Uninstallation (`dns uninstall`, `./uninstall`, `./linux/uninstall.sh`, `curl ... | bash`)
All entry points execute `run_uninstall` inside `linux/bin/dns` (supporting `--dry-run`):
1. **Reverts `openresolv`**: Removes active interface `dns` via `resolvconf -d dns`.
2. **Reverts `NetworkManager`**: Deletes `99-dns.conf` and `99-dns.conf.??????` atomic temp leftovers; runs `nmcli general reload conf` if NetworkManager is running (or prints `[WARN]` if stopped).
3. **Reverts `systemd-resolved`**: Reads `INTERFACE=...` from `/run/dns.resolved.state`, runs `resolvectl revert <iface>`, and deletes the state file and `dns.resolved.state.??????` leftovers.
4. **No lock file**: locks are held on directory fds (`/run/dnsctl` and the config directory), so there is no lock file to remove; a legacy `/run/dns.lock` from an older version is left in place (tmpfs, gone on reboot).
5. **Deletes user binary**: `$BIN_DIR/dns` (including broken symlinks).
6. **Deletes Home config**: `$CONFIG_DIR/config` and `$CONFIG_DIR/config.??????`; runs `rmdir "$CONFIG_DIR"` only if empty (unrelated user files are preserved with `[SKIP]`).
7. **Verifies cleanliness**: Re-checks every path and active backend state. Prints `[OK] Verified: ...` (or `[SKIP] Nothing to remove...`) and exits `0` only if 100% clean; otherwise lists every remaining item with exact manual recovery commands and exits `1`.

## 3. Environment Variables & Flags

| Name | Default | Purpose |
| --- | --- | --- |
| `DNS_BIN_DIR` | `$HOME/.local/bin` | Target install/uninstall directory |
| `DNS_CONFIG_DIR` | `${XDG_CONFIG_HOME:-$HOME/.config}/dns` | Per-user configuration directory in Home |
| `DNS_TEST_DOMAIN` | `example.com` | Domain used by lookup verification (`dns on`, `dns set`, `dns status`) |
| `DNS_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2` | Base URL override for remote `install` and `uninstall`; must be `https://` unless `DNS_ALLOW_INSECURE_BASE_URL=1` |
| `DNS_ROOT` | *(empty)* | Root prefix override for isolated testing; honored only with `DNS_TEST_MODE=1`, never forwarded through `sudo` in normal use |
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
| `/run/dnsctl` (directory, `0700`, root-owned) | Create / Lock (read-only fd) | Transient concurrency lock and transaction journal (`dns.journal` inside); no lock file is created, and no other local user can flock it | Mutating commands |
| `/run/NetworkManager/conf.d/99-dnsctl.conf` | Create (`0644`) / Delete | Transient NM drop-in (managed marker required) | Only while `dns on` (NM); deleted on `dns off`, rollback, uninstall. Legacy `99-dns.conf` (run/etc) is recognized and migrated only when it carries the managed marker |
| `/run/resolvconf/interfaces/dns-personal` | Create / Delete (via `resolvconf`) | Transient `openresolv` entry | Only while `dns on` (`openresolv`); deleted on `dns off`, rollback, uninstall. Legacy interface `dns` is recognized and migrated |
| `/run/dns.resolved.state` | Create (`0644`) / Delete | Transient `systemd-resolved` state | Only while `dns on` (`systemd-resolved`); deleted on `dns off`, rollback, uninstall |
| `/etc/resolv.conf` | Read | Active nameservers for `dns status` | `dns status` |

## 5. OS Changes & Privilege Requirements

- **No `root` / `sudo` required**: `install`, `linux/install.sh`, `dns set` (when custom DNS is off), `dns status`, `dns presets`, `dns help`, `dns on` when unset (refuses before elevating), and `--dry-run` on local user files.
- **`root` / `sudo` required**: `dns on`, `dns off`, `dns set` (when custom DNS is active), and uninstall reversion/removal of system-level overrides or locks.
- **Services & Shell**: Zero systemd units, zero cron jobs, zero daemons, zero edits to shell rc files.

## 6. Security Trade-Off, Reboot Persistence & Manual Reversion

- **Security trade-off (Home executable + `sudo`)**: The `dns` executable lives in `$HOME/.local/bin/dns` and re-runs itself with `sudo` for system DNS changes. Any program running as your user can modify files in your Home directory—including `~/.local/bin/dns`—and execute arbitrary code as root the next time `sudo` is invoked.
- **Does NOT persist across reboot**: `openresolv` interface (`dns`), NetworkManager drop-in (`/run/NetworkManager/conf.d/99-dns.conf`), `systemd-resolved` per-link overrides (`/run/dns.resolved.state`), the transaction journal (`/run/dnsctl/dns.journal`), and any legacy `/run/dns.lock`.
- **DOES persist across reboot**: `~/.config/dns/config` (never auto-applied on boot). Old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` files (starting with `# Managed by dns; do not edit manually.`) are detected and safely removed on `on`, `off`, and `uninstall`; unmanaged files and symlinks in `/etc/NetworkManager/conf.d` are never touched.
- **Manual reversion** (if automated reversion cannot run):
  - `openresolv`: `sudo resolvconf -d dns-personal` (legacy: `sudo resolvconf -d dns`)
  - `NetworkManager`: `sudo rm -f /run/NetworkManager/conf.d/99-dnsctl.conf /run/NetworkManager/conf.d/99-dns.conf && sudo nmcli general reload conf`
  - `systemd-resolved`: `sudo resolvectl revert <iface> && sudo rm -f /run/dns.resolved.state`

## 7. Manual Test Checklist (Real Systems)

### Real `NetworkManager` System
- [ ] Run `dns set <ip>` and `dns on`; confirm `/run/NetworkManager/conf.d/99-dnsctl.conf` exists and `/etc/NetworkManager/conf.d/99-dns.conf` is not created.
- [ ] Confirm `dns status` shows `Custom DNS : on`, your chosen servers, and notes that the `/run/NetworkManager/conf.d` override does not survive a reboot.
- [ ] (Migration check) Place a tool-managed `# Managed by dns; do not edit manually.` file at `/etc/NetworkManager/conf.d/99-dns.conf`; run `dns off` and verify it is removed while any unrelated file in `/etc/NetworkManager/conf.d/` stays untouched.
- [ ] Re-enable with `dns on`, reboot the machine, and confirm `/run/NetworkManager/conf.d/99-dnsctl.conf` is gone and `dns status` reports `Custom DNS : off`.

### Real `systemd-resolved` System
- [ ] Record baseline output of `resolvectl status <iface>` (prior DNS servers, domains, and default-route).
- [ ] Run `dns set <ip>` and `dns on`; confirm `resolvectl status <iface>` shows your chosen servers, domain `~.`, and `DefaultRoute: yes`.
- [ ] Confirm `dns status` shows the real upstream DNS server(s) instead of `127.0.0.53`.
- [ ] Run `dns off`; confirm `resolvectl status <iface>` matches your baseline settings.
- [ ] Re-enable with `dns on`, reboot the machine, and confirm `dns status` reports `Custom DNS : off` and the link uses its default DNS again.

## 8. Troubleshooting (Exit Codes)

| Exit Code | Cause | Resolution |
| --- | --- | --- |
| `1` | Invalid command/option, non-Linux OS, or incomplete uninstall | Check `dns help`, or follow the manual recovery commands printed by uninstall. |
| `2` | Root privileges required and `sudo` unavailable | Run as `root` or install `sudo`. |
| `3` | No supported DNS manager found | Ensure `openresolv`, running `NetworkManager`, or active `systemd-resolved` is available. |
| `4` | Invalid DNS IP address or unknown preset | Pass valid IPv4/IPv6 (no hostnames or leading-zero octets like `01.1.1.1`) or a preset from `dns presets`. |
| `5` | Missing servers or no personal DNS configured yet | Run `dns set <ip> [ip...]` before `dns on`. |
| `6` | Another `dns` command holds the system/config lock | Wait for the concurrent command to finish. |
| `7` | DNS manager apply/revert failed | Check `nmcli general`, `resolvectl status`, or `resolvconf`. |
| `8` | DNS lookup verification failed (rolled back) | Check connectivity, set `DNS_TEST_DOMAIN`, or pass `--no-verify` for private/offline networks. |
| `9` | Interrupted by signal (`INT`/`TERM`/`HUP`) | Automatic rollback ran; verify with `dns status`. |
| `10` | Config/lock I/O failure or refused symlink target | Check disk space, permissions, and ensure `~/.config/dns/config` is not a symlink. |

## 9. v1.0.2 Hardening Notes

- **Privilege boundary**: `DNS_ROOT`, `DNS_BIN_DIR`, and `DNS_COMPLETION_FILE` never reach privileged operations outside explicit `DNS_TEST_MODE=1` (test harness only). As root, config overrides are accepted only inside the invoker's Home, checked after resolving symlinks and rejecting `..` components; manifest paths that textually sit under Home but resolve outside it are never honored. Elevation re-executes the canonical executable path and warns against NOPASSWD. A root-owned privileged helper is still future work.
- **Locking**: every mutation is serialized — a system lock (`flock` on a read-only fd of the dedicated root-owned `/run/dnsctl` directory, mode `0700`, created without following symlinks and refused if symlinked or owned by someone else) plus a per-user config lock (`flock` on a read-only fd of the config directory) for profile/config-only changes and uninstall. No lock file is created, truncated, or chowned, so a planted symlink at a legacy lock path is never followed, and no other local user can flock the system lock to block `dns`.
- **Journal & recovery**: before mutating (including `dns off`), the prior state is written to `/run/dnsctl/dns.journal` (fsynced), and removal intent for each manager is journaled before its override is removed. Signals during rollback are deferred; unknown prior state aborts `dns on` before mutation, while `dns off` still removes a corrupt/unparseable managed override with a warning that it cannot be restored on rollback (recorded as unrestorable in the journal, so rollback/`recover` report it honestly instead of claiming full restoration). Rollback and `recover` restore and verify every manager in the snapshot before the journal is cleared. `dns recover` restores the journaled prior state after the process is killed or crashes mid-change (for an interrupted `off`, the prior override comes back; run `dns off` again to disable it); new mutations refuse to run while a journal exists. External probe/backend children never inherit the lock file descriptors, so an orphaned `dig`/`getent` cannot keep the lock and block `dns recover` after a `kill -9`. The journal lives in `/run/dnsctl` (tmpfs) and does not survive a reboot; the ephemeral NetworkManager/systemd-resolved overrides vanish then too.
- **Verification**: direct server probing (`dig`) and effective system resolution (system lookup + live server list) are checked and reported separately; expected servers are never substituted for unreadable live servers in `dns status`.
- **Namespaces & ownership**: NetworkManager drop-in is `99-dnsctl.conf`, openresolv interface is `dns-personal`; legacy `99-dns.conf` / interface `dns` are migrated only when managed. Unmanaged files at any of these names, and foreign binary/completion files, are never overwritten or deleted.
- **Installer**: strict arguments (`--help`, `--dry-run`, `--force`, `--no-completion`), absolute-path and sudo preflight, foreign/downgrade refusal, staged + verified + rolled-back installation of binary, completion, and `~/.local/share/dns/install-manifest`, which uninstall consumes to find custom locations.
- **Downloads**: HTTPS-only base and redirects, connect/total timeouts, 1 MiB size cap, syntax + expected-version checks, and SHA-256 verification when `SHA256SUMS` or explicit expected hashes are available (a present manifest missing a needed entry fails closed; values are never shifted between files). Signed release checksums remain future work; until then HTTPS plus the pinned tag are the trust anchor.
