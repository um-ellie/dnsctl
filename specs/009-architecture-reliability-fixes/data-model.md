# Data Model: Architecture & Reliability Fixes

**Feature**: `009-architecture-reliability-fixes`  
**Date**: 2026-12-16

## Entities

### 1. Saved DNS Configuration
* **Linux**: `/etc/dnsctl.conf` (`CONF_FILE`) — `SERVERS="<ip1> [ip2...]"`
* **Windows**: `%ProgramData%\dnsctl\config.json` (`$ConfigFile`) — `{ "servers": ["<ip1>", ...] }`
* **Rules**:
  * Written atomically via temp file + rename.
  * Validated as non-empty list of valid IPv4/IPv6 addresses (or resolved from a preset name in `dns-set`).
  * Missing, unreadable, or malformed config falls back to the `cloudflare` preset on `dns-on` and `none` in `dns-status`.

### 2. Active DNS State
* **Linux**:
  * `openresolv`: managed interface `dnsctl` (`resolvconf -l dnsctl`)
  * `NetworkManager`: `/etc/NetworkManager/conf.d/99-dnsctl.conf` (`NM_DROPIN`)
  * `systemd-resolved`: `/run/dnsctl.resolved.state` (`RESOLVED_STATE`) with `INTERFACE=<iface>` and `SERVERS=<ip1> ...`
* **Windows**:
  * `%ProgramData%\dnsctl\state.json` (`$StateFile`) with `active`, `interface_index`, `interface_alias`, `applied_servers`, `prior_ipv4`, `prior_ipv6`.
* **State Transitions**:
  * `off` → `on` via `dns-on` (reads Saved DNS Configuration, applies to active manager/adapter, verifies via system resolver, writes state).
  * `on` → `on` via `dns-set` (validates new servers, applies & verifies with rollback armed through config write; reverts old interface if default-route interface changed).
  * `on` → `off` via `dns-off` (restores prior DNS, removes active state).
  * `on` (adapter switch failed on new adapter after reverting old adapter) → `off` (clears persisted active state).

### 3. DNS Preset Catalog
* Canonical ordered list: `cloudflare` (`1.1.1.1 1.0.0.1`), `google` (`8.8.8.8 8.8.4.4`), `quad9` (`9.9.9.9 149.112.112.112`).
* Single source of truth drives preset resolution, `dnsctl presets`, and help output.
