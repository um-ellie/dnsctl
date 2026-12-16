# Data Model: Cross-Platform `dnsctl`

**Feature**: `003-cross-platform-dnsctl` | **Date**: 2026-12-16

## 1. Saved DNS Configuration

### Linux (`/etc/dnsctl.conf`)
- **Format**: Key-value text (`SERVERS="1.1.1.1 1.0.0.1"`), mode `0644`, root-owned.
- **Validation**: Every token must be a valid IPv4 (no leading-zero octets, 0–255) or valid IPv6 address. Missing, empty, unreadable, or malformed files fall back to `cloudflare` (`1.1.1.1 1.0.0.1`).

### Windows 11 (`%ProgramData%\dnsctl\config.json`)
- **Format**: JSON object:
  ```json
  {
    "servers": ["1.1.1.1", "1.0.0.1"]
  }
  ```
- **Validation**: Non-empty array of valid IPv4/IPv6 strings. Missing, empty, or invalid JSON falls back to `cloudflare` (`["1.1.1.1", "1.0.0.1"]`).

## 2. Prior DNS Snapshot (Windows 11)

### `%ProgramData%\dnsctl\state.json`
- **Purpose**: Stores the exact pre-override state of the active network adapter so `dns-off`, automatic rollback, and `uninstall.ps1` can restore `DHCP` vs `Static` accurately.
- **Fields**:
  - `active`: boolean (`true` when custom DNS is active)
  - `interface_index`: integer (Windows `InterfaceIndex` of the modified adapter)
  - `interface_alias`: string (human-readable adapter name, e.g., `"Wi-Fi"`, `"Ethernet"`)
  - `applied_servers`: string[] (servers applied by `dnsctl`)
  - `prior_ipv4`: `{ "mode": "dhcp" | "static", "servers": string[] }`
  - `prior_ipv6`: `{ "mode": "dhcp" | "static", "servers": string[] }`
- **State Transitions**:
  1. `off` -> `dns-on`: Snapshot `prior_ipv4` / `prior_ipv6` from active adapter -> apply new servers -> verify lookup -> write `state.json` (`active: true`). If apply or lookup fails -> restore `prior_ipv4` / `prior_ipv6` and remove `state.json`.
  2. `on` (servers A) -> `dns-set` (servers B): Keep original `prior_ipv4` / `prior_ipv6` from `state.json` -> apply B -> verify lookup -> update `applied_servers` in `state.json` and `config.json`. If B fails -> reapply A and keep `state.json` / `config.json` unchanged.
  3. `on` -> `dns-off`: Read `state.json` -> restore `prior_ipv4` / `prior_ipv6` (`-ResetServerAddresses` for `dhcp`, `-ServerAddresses` for `static`) -> remove `state.json`.
  4. `off` -> `dns-off`: `state.json` absent -> no-op, exit `0`.

## 3. Built-in Presets (Shared Parity)

| Preset | Servers |
| --- | --- |
| `cloudflare` | `1.1.1.1`, `1.0.0.1` |
| `google` | `8.8.8.8`, `8.8.4.4` |
| `quad9` | `9.9.9.9`, `149.112.112.112` |
