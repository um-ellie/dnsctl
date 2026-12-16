# Data Model: Harden and Optimize dnsctl

**Feature**: `005-harden-optimize-dnsctl` | **Date**: 2026-12-16

## Entities

### 1. DNS Configuration
- **Linux**: `/etc/dnsctl.conf` (`SERVERS="<ip1> [ip2 ...]"`)
- **Windows**: `%ProgramData%\dnsctl\config.json` (`{ "servers": ["<ip1>", ...] }`)
- **Validation Rules**:
  - Non-empty list of valid IPv4 or IPv6 addresses (including IPv4-mapped IPv6 such as `::ffff:1.1.1.1`).
  - Written atomically; on active `dns-set`, synchronized with active system DNS (config write failure triggers rollback of active DNS).

### 2. Adapter / Manager Snapshot (State)
- **Windows**: `%ProgramData%\dnsctl\state.json`
  - `active`: boolean
  - `interface_index`: integer
  - `interface_alias`: string
  - `applied_servers`: string[]
  - `prior_ipv4`: `{ mode: "dhcp" | "static", servers: string[] }`
  - `prior_ipv6`: `{ mode: "dhcp" | "static", servers: string[] }`
- **Linux**:
  - `openresolv` / `NetworkManager`: Derived from backend state (`resolvconf -l dnsctl` or `/etc/NetworkManager/conf.d/99-dnsctl.conf`) + in-memory `PREV_ACTIVE` / `PREV_SERVERS` during mutation.
  - `systemd-resolved`: `/run/dnsctl.resolved.state` storing `INTERFACE`, `PREV_ACTIVE`, `PREV_SERVERS` for exact per-link rollback and restoration.

### 3. Built-in Preset
- Read-only mapping of preset name to ordered DNS server list:
  - `cloudflare`: `1.1.1.1`, `1.0.0.1`
  - `google`: `8.8.8.8`, `8.8.4.4`
  - `quad9`: `9.9.9.9`, `149.112.112.112`

### 4. Verification Options
- `DNSCTL_TEST_DOMAIN` (env var, default `example.com`)
- `--no-verify` (CLI flag for `on` and `set`)
- Progressive retry schedule: 3 attempts with `0.2s` and `0.5s` backoff intervals.

## State Transitions

```text
[Off] --(dns-on / dns-set when off)--> [Applying] --(verify ok or --no-verify)--> [On]
                                           |
                                 (apply/verify/conf-write fail)
                                           v
                                      [Rollback] --> [Off]

[On] --(dns-set new)--> [Applying] --(verify ok & conf saved)--> [On (new)]
                            |
                  (apply/verify/conf-write fail)
                            v
                       [Rollback] --> [On (previous)]

[On] --(dns-off)--> [Restoring per-family/backend prior state] --> [Off]
```
