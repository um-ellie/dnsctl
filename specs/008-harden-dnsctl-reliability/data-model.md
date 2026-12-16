# Data Model: Harden dnsctl Reliability and Status UX

## Configuration & State Entities

### 1. Saved DNS Configuration
- **Linux**: `${ROOT}/etc/dnsctl.conf` (`SERVERS="<ip1> [ip2...]"`)
- **Windows**: `%ProgramData%\dnsctl\config.json` (`{ "servers": ["<ip1>", ...] }`)
- **Validation Rules**:
  - At least one valid IPv4 or IPv6 address (or resolved preset name: `cloudflare`, `google`, `quad9`).
  - IPv4 octets must be `0..255` with no leading zeros (`01` rejected).
  - IPv6 must be valid RFC-compliant unicast/standard notation (rejects bare `::`, `:::`, >8 hextets, invalid embedded IPv4).

### 2. Active State (Linux `systemd-resolved` & Windows)
- **Linux (`systemd-resolved`)**: `${ROOT}/run/dnsctl.resolved.state`
  - `INTERFACE=<iface_name>`
  - `SERVERS=<ip1> [ip2...]`
- **Windows**: `%ProgramData%\dnsctl\state.json`
  - `active`: boolean (`true`)
  - `interface_index`: integer (active adapter `ifIndex` when applied)
  - `interface_alias`: string (adapter name)
  - `applied_servers`: string[]
  - `prior_ipv4`: string[] (pre-`dnsctl` IPv4 DNS servers, empty if DHCP)
  - `prior_ipv6`: string[] (pre-`dnsctl` IPv6 DNS servers, empty if DHCP)

### 3. Adapter Transition State (Windows)
When `state.json` exists (`active == true`) and `Get-ActiveAdapter` returns a different `ifIndex` than `state.interface_index`:
1. Restore `state.interface_index` using `state.prior_ipv4` and `state.prior_ipv6`.
2. Snapshot the new `adapter.ifIndex` prior DNS settings.
3. Apply target servers to the new `adapter.ifIndex` and update `state.json`.
