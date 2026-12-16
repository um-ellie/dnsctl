# CLI Contract: `dnsctl` (Linux & Windows 11)

**Feature**: `003-cross-platform-dnsctl` | **Date**: 2026-12-16

## Commands

Both Linux and Windows 11 expose the exact same commands:
- `dns-on [-h|--help]` / `dnsctl on`
- `dns-off [-h|--help]` / `dnsctl off`
- `dns-set <preset|ip...> [-h|--help]` / `dnsctl set <preset|ip...>`
- `dns-status [-h|--help]` / `dnsctl status`

## `dns-status` Output Format (4 lines, non-privileged)

```text
Custom DNS : <on|off>
Servers    : <space-separated IPs or none>
Manager    : <openresolv|NetworkManager|Windows-DnsClient|unknown>
Lookup     : <ok|failed>
```

## Exit Codes (Unified Across Platforms)

| Code | Meaning |
| --- | --- |
| `0` | Success |
| `1` | Usage / unknown option or command |
| `2` | Elevation required and unavailable/declined |
| `3` | No supported DNS manager / active adapter found |
| `4` | Invalid IP address or unknown preset |
| `5` | Missing required arguments (`dns-set`) |
| `6` | Another `dnsctl` instance holds the lock |
| `7` | Backend apply/remove failure |
| `8` | Post-change DNS lookup verification failed (rolled back) |
| `9` | Interrupted by signal |
| `10` | Internal/state I/O failure |
