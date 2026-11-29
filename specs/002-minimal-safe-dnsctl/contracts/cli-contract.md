# CLI & Exit-Code Contract: Minimal Safe dnsctl

**Feature**: `002-minimal-safe-dnsctl` | **Date**: 2026-11-29

## Commands & Arguments

All commands share a single executable (`bin/dnsctl`) invoked directly or via 4 symlinks:

| Invocation | Options / Arguments | Root / Lock | Behavior |
|------------|---------------------|-------------|----------|
| `dns-on` / `dnsctl on` | `[-h\|--help]` | Root (`sudo`) + `flock` | Apply `SERVERS` from `/etc/dnsctl.conf` (fallback `cloudflare` if empty/missing/malformed). Verify lookup (up to 3x, 1s wait); rollback exact previous state on failure. Print 1 line on success. |
| `dns-off` / `dnsctl off` | `[-h\|--help]` | Root (`sudo`) + `flock` | Idempotently remove only `dnsctl`'s entry (`openresolv` `dnsctl` iface or NM `99-dnsctl.conf`). Never touch unrelated DNS. Print 1 line on success. |
| `dns-set` / `dnsctl set` | `<server\|preset> [server...] \| [-h\|--help]` | Root (`sudo`) + `flock` | Validate preset (`cloudflare`, `google`, `quad9`) or IPv4/IPv6 addresses. If DNS is currently on, apply & verify (3 retries, 1s wait) before updating config (rollback to prior active servers on failure). Write `/etc/dnsctl.conf` atomically (`0644`, `root`). Print 1 line on success. |
| `dns-status` / `dnsctl status` | `[-h\|--help]` | Non-root, no lock | Print 4 short lines: `Custom DNS`, `Servers`, `Manager`, and `Lookup`. |
| `dnsctl` | `[-h\|--help]` | Non-root, no lock | Print concise 2-3 line usage text. |

## Output Format Contracts

- **Success (mutating commands)**: Single calm line to `stdout`:
  - `dns-on`: `Custom DNS enabled: <servers> (backend: <backend>).`
  - `dns-off` (was on): `Custom DNS disabled; original DNS restored (backend: <backend>).`
  - `dns-off` (already off): `Custom DNS is already off (backend: <backend>).`
  - `dns-set` (off): `Saved DNS servers: <servers> (run dns-on to activate).`
  - `dns-set` (on): `Saved and applied DNS servers: <servers> (backend: <backend>).`
- **`dns-status` (4 short lines to `stdout`)**:
  ```text
  Custom DNS : on|off
  Servers    : <space-separated IPs or none>
  Manager    : openresolv|NetworkManager|unknown
  Lookup     : ok|failed
  ```
- **Errors**: Single calm line to `stderr` (`Error: <message>`), except unknown command/option which may include a short usage hint on the line or single usage line.
- **Help (`-h`/`--help`)**: 2-3 lines to `stdout` per command; exits `0`.

## Distinct Exit Codes

Every distinct error category maps to a unique non-zero exit code:

| Exit Code | Error Category | Example Condition |
|-----------|---------------|-------------------|
| `0` | Success | Command or `--help` completed cleanly |
| `1` | Unknown command or option | Unknown subcommand, `--persist`, `--save`, `--delete`, `-y`, `--yes`, unknown flag |
| `2` | Not root and no `sudo` | Invoked as non-root for mutating command when `sudo` is unavailable |
| `3` | No supported DNS manager | Neither `openresolv` nor running `NetworkManager` detected |
| `4` | Invalid IP or unknown preset | Malformed IPv4/IPv6 or unknown preset name passed to `dns-set` |
| `5` | No servers given | `dns-set` invoked with zero server/preset arguments |
| `6` | Runtime lock already held | `flock -n` fails because another `dnsctl` command is active |
| `7` | Backend command failure | `resolvconf` or `nmcli` exits non-zero (triggers rollback) |
| `8` | Lookup verification failure | `timeout 3 getent hosts example.com` fails all 3 retries (triggers rollback) |
| `9` | Interrupted by signal | `SIGINT`, `SIGTERM`, or `SIGHUP` received (triggers rollback if armed) |
| `10` | I/O failure | Atomic write, lock-directory, or lock-file permission error |

## Environment Override Contract

- `DNSCTL_ROOT`: Single optional directory prefix for filesystem paths (`/etc/dnsctl.conf`, `/etc/NetworkManager/conf.d/99-dnsctl.conf`, `/etc/resolv.conf`, `/etc/resolvconf.conf`, `/run/dnsctl.lock`, `/run/resolvconf/interfaces/dnsctl`). Empty (`""`) in production.
- No other test-only environment variables exist in `bin/dnsctl`.
