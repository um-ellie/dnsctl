# Data Model: dnsctl

**Feature**: `001-dnsctl-switcher` | **Date**: 2026-11-29

## 1. Persistent Configuration (`/etc/dnsctl.conf`)

Single human-readable `KEY=VALUE` file owned by `root:root` (`0644`), readable by `dns-status` and editable only with elevated privileges.

| Key | Format | Default | Description |
|-----|--------|---------|-------------|
| `SERVERS` | Space-separated IP literals in quotes (`"1.1.1.1 1.0.0.1"`) | `""` (empty until `dns-set`) | Active custom DNS server list applied by `dns-on` |
| `PERSIST` | `yes` \| `no` | `no` | Whether custom DNS override should be re-applied / retained across reboots |
| `PRESET_<name>` | Space-separated IP literals in quotes | None | User-defined named preset (`<name>` matches `^[a-zA-Z0-9_-]+$`) |

### Validation Rules
- **Server addresses**: Each token in `SERVERS` and `PRESET_<name>` MUST pass pure-Bash IPv4 or IPv6 literal validation (hostnames, CIDR masks, ports, and malformed octets/hextets are rejected).
- **Preset names**: Must match `^[a-zA-Z0-9_-]+$`, must not start with `-`, and must not collide with built-in names (`cloudflare`, `google`, `quad9`) when saving via `dns-set --save`.
- **File safety**: Parsed line-by-line (ignoring blank lines and `#` comments) rather than sourced as shell code; updated atomically via temp file + `mv`.

## 2. Built-in Presets (Read-Only in Script)

| Preset Name | Servers |
|-------------|---------|
| `cloudflare` | `1.1.1.1 1.0.0.1` |
| `google` | `8.8.8.8 8.8.4.4` |
| `quad9` | `9.9.9.9 149.112.112.112` |

## 3. Runtime / Backend State

Derived directly from the active backend rather than duplicated in a separate state database, preventing drift between `dnsctl` and system DNS state:

| Concept | openresolv Backend | NetworkManager Backend |
|---------|--------------------|------------------------|
| **Override Active** | `resolvconf -l dnsctl` has entries (or `$ROOT/run/resolvconf/interfaces/dnsctl` exists) | `$ROOT/etc/NetworkManager/conf.d/99-dnsctl.conf` exists |
| **Override Target** | Interface slot `dnsctl` (`resolvconf -m 0 -x -a dnsctl`) | Drop-in `$ROOT/etc/NetworkManager/conf.d/99-dnsctl.conf` (`[global-dns-domain-*]`) |
| **Active System DNS** | `nameserver` entries read from `$ROOT/etc/resolv.conf` | `nameserver` entries read from `$ROOT/etc/resolv.conf` |
| **Rollback Snapshot** | In-memory prior `ACTIVE` state (`on`/`off`) and prior `SERVERS` string during `dns-on` / active `dns-set` | In-memory prior `ACTIVE` state (`on`/`off`) and prior `SERVERS` string during `dns-on` / active `dns-set` |

## 4. State Transitions

```text
[OFF (default DNS)] --(dns-on, lookup OK)-------> [ON (custom DNS, PERSIST=no|yes)]
[OFF (default DNS)] --(dns-on, lookup FAIL)-----> [OFF (automatic rollback)]
[ON (custom DNS)]  --(dns-off)------------------> [OFF (PERSIST=no, original DNS restored)]
[ON (custom DNS)]  --(dns-set valid, lookup OK)-> [ON (updated SERVERS applied)]
[ON (custom DNS)]  --(dns-set valid, lookup FAIL)->[ON (rolled back to prior SERVERS)]
[OFF (PERSIST=no)] --(reboot / boot-sync)-------> [OFF (any stale NM drop-in removed)]
[ON (PERSIST=yes)] --(reboot / boot-sync)-------> [ON (custom DNS re-applied)]
```
