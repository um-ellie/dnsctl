# CLI Contract: `dns`

**Feature**: `013-dns-cli-redesign`  
**Date**: 2026-12-25  
**Executable**: `~/.local/bin/dns` (source: `linux/bin/dns`)

## Synopsis

```text
dns <command> [options]
```

Only the single `dns` command is installed. No `dnsctl`, `dns-on`, `dns-off`, `dns-set`, or `dns-status` symlinks or aliases are installed or dispatched.

## Commands

### `dns` / `dns help` / `dns -h` / `dns --help`
- **Privileges**: User (no `sudo`).
- **Behavior**: Prints concise usage listing `on`, `off`, `set`, `status`, `presets`, `uninstall`, and `help`, plus a short personal-DNS quickstart (`dns set <ip>` then `dns on`).
- **Exit**: `0`.

### `dns set [--no-verify] <ip|preset> [ip...]`
- **Privileges**:
  - When custom DNS is **inactive**: User (no `sudo`, no lock).
  - When custom DNS is **active**: Auto-elevates via `sudo` if non-root, acquires `/run/dns.lock`.
- **Arguments**:
  - Either a single built-in preset name (`cloudflare`, `google`, `quad9`) OR one or more valid IPv4/IPv6 addresses (including IPv4-mapped IPv6).
  - Rejects unknown options (`1`), missing args (`5`), hostnames / invalid IPs / leading-zero IPv4 octets (`4`).
- **Behavior**:
  1. Validates arguments before touching any file or DNS manager.
  2. If custom DNS is active: snapshots prior active servers, arms rollback, applies new servers via active backend, verifies lookup via `DNS_TEST_DOMAIN` (unless `--no-verify` is passed), and keeps rollback armed while updating `$CONFIG_FILE`.
  3. Writes `SERVERS="<ips>"` atomically to `$CONFIG_FILE` (refuses symlinks; mode `0600` in mode `0700` dir; preserves invoking user `UID:GID` if elevated).
  4. Prints `[OK]` lines with exact config file path, saved servers, manager and before/after active servers (if active), and lookup result (`ok` or `skipped`).
  5. Prints `[WARN]` hint if a private/loopback IP was saved (noting `--no-verify` / `DNS_TEST_DOMAIN` for isolated networks).

### `dns on [--no-verify]`
- **Privileges**: Auto-elevates via `sudo` if non-root, acquires `/run/dns.lock`.
- **Arguments**: Rejects positional arguments (`1`).
- **Behavior**:
  1. Resolves invoking user's `$CONFIG_FILE` (via `SUDO_USER` + `getent passwd` when elevated).
  2. If no valid servers are saved in `$CONFIG_FILE`, refuses with exit `5`: prints error instructing the user to run `dns set <ip>` first. Never falls back to a public preset.
  3. Detects backend (`openresolv`, `NetworkManager`, `systemd-resolved`; exit `3` if none).
  4. Snapshots prior active state, arms rollback, applies saved servers, runs 3-attempt lookup check (`0.2s`, `0.5s` backoff, `1s` timeout) unless `--no-verify`.
  5. On apply failure (`7`), lookup failure (`8`), or `INT`/`TERM`/`HUP` (`9`), rolls back to exact previous DNS state and prints clearly whether previous DNS was restored.
  6. Prints `[OK]` with manager, previous state/servers, active servers, active override path/entry, and lookup result.

### `dns off`
- **Privileges**: Auto-elevates via `sudo` if non-root, acquires `/run/dns.lock`.
- **Arguments**: Rejects extra args (`1`).
- **Behavior**:
  1. Detects backend (exit `3` if none).
  2. Checks for both new (`dns`) and legacy (`dnsctl`) active overrides.
  3. If neither is active: prints `[SKIP] Custom DNS is already off (manager: <backend>).` and exits `0`.
  4. Removes active override(s) and reloads/reverts the manager immediately.
  5. Prints `[OK]` with manager, removed override path/entry, previous active servers, and restoration confirmation.

### `dns status [--fast]`
- **Privileges**: User (no `sudo`, no lock, strictly read-only).
- **Output**:
  ```text
  Custom DNS : on|off
  Servers    : <active nameservers or none>
  Saved      : <saved servers from user config or none>
  Config     : <resolved path to user config file>
  Manager    : openresolv|NetworkManager|systemd-resolved|unknown
  Lookup     : ok|failed|skipped
  ```
  If legacy `/etc/dnsctl.conf` or a legacy `dnsctl` override exists, emits an extra `[WARN]` notice explaining the legacy path and how to clean it (`dns uninstall` or `dns off`).
- **Exit**: `0`.

### `dns presets`
- **Privileges**: User (no `sudo`).
- **Output**: Lists optional built-in presets (`cloudflare`, `google`, `quad9`) and their IP addresses, noting they are optional shortcuts for `dns set <preset>`.
- **Exit**: `0`.

### `dns uninstall [--dry-run]`
- **Privileges**: Removes user files directly; uses `sudo` only if a system-level override, runtime lock, or legacy `/etc` file requires elevation.
- **Behavior**: Executes the exact same reversion, cleanup, and post-uninstall verification contract as `linux/uninstall.sh` (see [installer-contract.md](installer-contract.md)), including removing `$BIN_DIR/dns` itself and empty `$CONFIG_DIR`. With `--dry-run`, prints every planned action prefixed with `[DRY-RUN]` without modifying any file or DNS setting.
- **Exit**: `0` if clean (or `--dry-run`), `1` if any override or file could not be reverted/removed.

## Exit Codes

| Code | Meaning |
| --- | --- |
| `0` | Success (or idempotent no-op / `--dry-run`) |
| `1` | Invalid usage, unknown command/option, or incomplete uninstall |
| `2` | Root privileges required and `sudo` unavailable |
| `3` | No supported DNS manager found |
| `4` | Invalid DNS IP address or unknown preset |
| `5` | Missing servers (`dns set` with no args, or `dns on` with no saved personal DNS) |
| `6` | Another `dns` command already holds `/run/dns.lock` |
| `7` | DNS manager apply/revert failed |
| `8` | DNS lookup verification failed (rolled back) |
| `9` | Interrupted by signal `INT`/`TERM`/`HUP` (rolled back) |
| `10` | Config/lock file I/O failure or unsafe symlink target |

## Environment Variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `DNS_BIN_DIR` | `${HOME}/.local/bin` | Binary directory for install/uninstall |
| `DNS_CONFIG_DIR` | `${XDG_CONFIG_HOME:-${HOME}/.config}/dns` | User Home configuration directory |
| `DNS_TEST_DOMAIN` | `example.com` | Lookup verification domain |
| `DNS_ROOT` | *(empty)* | Isolated test root prefix (prefixes `/etc`, `/run`, `/usr/sbin`, `/sbin`) |
