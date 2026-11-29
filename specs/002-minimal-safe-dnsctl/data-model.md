# Data Model: Minimal Safe dnsctl Refactor

**Feature**: `002-minimal-safe-dnsctl` | **Date**: 2026-11-29

## Entities

### 1. Configuration File (`${DNSCTL_ROOT}/etc/dnsctl.conf`)

Persistent user preference storing the configured DNS servers.

| Field | Format / Type | Rules & Defaults |
|-------|---------------|------------------|
| `SERVERS` | Space-separated list of IPv4/IPv6 addresses | Quoted string (`SERVERS="1.1.1.1 1.0.0.1"`). Validated strictly on `dns-set`. If missing, empty, unreadable, or malformed on read, treated as empty (`""`) without error; `dns-on` falls back to `cloudflare`. |

- **Permissions & Ownership**: Mode `0644`, owned by `root:root` (set when running as UID `0`).
- **Write Semantics**: Atomic replacement via `mktemp "${CONF_FILE}.XXXXXX"` in `${DNSCTL_ROOT}/etc`, `chmod 0644`, `chown`, and `mv -f`.

### 2. Built-in Presets (Immutable)

| Preset Name | Server Addresses |
|-------------|-----------------|
| `cloudflare` | `1.1.1.1 1.0.0.1` |
| `google` | `8.8.8.8 8.8.4.4` |
| `quad9` | `9.9.9.9 149.112.112.112` |

- No custom preset storage or mutation (`--save`, `--delete` removed).

### 3. Active Runtime Override State (Backend-Owned)

Temporary DNS override active only until `dns-off` or system reboot.

| Backend | Override Artifact / Command | Active Check | Previous-Server Extraction |
|---------|----------------------------|--------------|----------------------------|
| `openresolv` | Interface `dnsctl` via `resolvconf -m 0 -x -a dnsctl` / `resolvconf -d dnsctl` | `resolvconf -l dnsctl` non-empty or `${DNSCTL_ROOT}/run/resolvconf/interfaces/dnsctl` exists | Parse `nameserver <ip>` lines from `resolvconf -l dnsctl` (or interface file) |
| `NetworkManager` | Drop-in `${DNSCTL_ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf` (`[global-dns-domain-*]\nservers=<csv>`) + `nmcli general reload conf` | Drop-in file exists | Parse `servers=` line from drop-in file, converting commas to spaces |

### 4. Runtime Lock File (`${DNSCTL_ROOT}/run/dnsctl.lock`)

- Created with `umask 077` and tightened via `chmod 0600` (owned by `root` when UID is `0`) so unprivileged local users cannot open it read-only to hold `flock`.
- Held exclusively via `flock -n` on an open file descriptor (`9`) for the duration of mutating commands (`dns-on`, `dns-off`, `dns-set`).
- Never removed while held; automatically unlocked by the kernel on process exit or crash.

## State Transitions

```text
[Off] --(dns-on: apply + 3-retry lookup OK)--> [On (servers S)]
[Off] --(dns-on: apply/lookup fail or signal)--> [Off] (rollback removes entry)

[On (servers A)] --(dns-set B: apply B + 3-retry lookup OK)--> [On (servers B)] + atomic config update
[On (servers A)] --(dns-set B: apply/lookup fail or signal)--> [On (servers A)] + config unchanged

[On (servers A)] --(dns-off: remove dnsctl entry)--> [Off]
[Off]            --(dns-off: no-op)--> [Off]
```
