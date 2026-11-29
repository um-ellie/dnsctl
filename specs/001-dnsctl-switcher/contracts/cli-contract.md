# CLI Contract: dnsctl

**Feature**: `001-dnsctl-switcher` | **Date**: 2026-11-29

## Entrypoints

`dnsctl` is installed at `/usr/local/bin/dnsctl` with four symlinks in `/usr/local/bin/`:
- `dns-on` → `dnsctl on`
- `dns-off` → `dnsctl off`
- `dns-set` → `dnsctl set`
- `dns-status` → `dnsctl status`

## Commands & Flags

### `dns-on` (`dnsctl on`)
Activate the saved custom DNS servers system-wide.

```text
Usage: dns-on [-p|--persist] [-h|--help]
```

- `-p, --persist`: Keep custom DNS active across reboots (`PERSIST=yes`). Default is non-persistent (`PERSIST=no`).
- `-h, --help`: Print help text and exit `0` without elevating.
- **Behavior**:
  - Requires root (auto-elevates if non-root).
  - Fails with exit `1` if no servers are configured (`SERVERS` empty).
  - Detects backend (`openresolv` then `NetworkManager`), applies `SERVERS`, verifies lookup (`example.com`, 2s timeout).
  - On lookup failure, rolls back immediately and exits `1` with one-line rollback error.
  - On success, exits `0` with one-line confirmation naming active servers and detected backend.

### `dns-off` (`dnsctl off`)
Remove custom DNS override and restore original DNS behavior.

```text
Usage: dns-off [-h|--help]
```

- `-h, --help`: Print help text and exit `0` without elevating.
- **Behavior**:
  - Requires root (auto-elevates if non-root).
  - Idempotent: if already off, ensures `PERSIST=no` and prints a one-line message (`Custom DNS is already off (backend: <backend>).`) and exits `0`.
  - Otherwise removes the `dnsctl` override (`resolvconf -d dnsctl` or removes NM drop-in + `nmcli general reload conf`), sets `PERSIST=no`, and prints one-line confirmation.

### `dns-set` (`dnsctl set`)
Configure custom DNS servers or select/manage named presets.

```text
Usage:
  dns-set <server|preset> [server...]
  dns-set --save <name> <server> [server...]
  dns-set --delete <name>
  dns-set --list
  dns-set [-h|--help]
```

- Positional `<server|preset>`:
  - If a single argument matches a built-in (`cloudflare`, `google`, `quad9`) or saved custom preset, expands to that preset's servers.
  - Otherwise validates all arguments as IPv4 or IPv6 literals. Rejects invalid inputs on line 1 with exit `1` without modifying `/etc/dnsctl.conf` or active DNS.
  - Saves `SERVERS` to `/etc/dnsctl.conf`.
  - If custom DNS is currently active, immediately applies new servers via active backend and runs lookup verification; rolls back to prior `SERVERS` if lookup fails (exit `1`).
- `--save <name> <server> [server...]`: Validates `<name>` and server IPs, writes `PRESET_<name>` to `/etc/dnsctl.conf`. Rejects built-in preset names.
- `--delete <name>`: Removes `PRESET_<name>` from `/etc/dnsctl.conf` (rejects built-in names or unknown presets).
- `--list`: Prints configured `SERVERS` and available built-in + custom presets (no root required).
- `-h, --help`: Print help text and exit `0` without elevating.

### `dns-status` (`dnsctl status`)
Display compact system DNS status (no root required).

```text
Usage: dns-status [-h|--help]
```

- **Output format** (4 concise lines):
  ```text
  Custom DNS : on (persist: no)          # or: off
  Servers    : 1.1.1.1 1.0.0.1           # active nameservers (configured if different)
  Manager    : NetworkManager            # openresolv | NetworkManager | unknown
  Lookup     : ok (example.com)          # ok (example.com) | failed (example.com)
  ```
- Exits `0` after printing status.

### `dnsctl boot-sync` (Internal Boot Hook)
Invoked at boot by `dnsctl.service` (not user-facing):
- If `PERSIST=yes` and `SERVERS` is non-empty, applies `SERVERS` via detected backend (non-interactive).
- If `PERSIST=no`, removes any leftover override cleanly.

## Exit Codes

| Code | Meaning |
|------|---------|
| `0` | Success (including idempotent `dns-on`/`dns-off` and `--help`) |
| `1` | Validation error, missing configuration, lookup/rollback failure, or user cancellation |
| `2` | Unsupported environment (neither openresolv nor NetworkManager detected) |
