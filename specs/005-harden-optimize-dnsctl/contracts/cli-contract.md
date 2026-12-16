# CLI Contract: dnsctl (vNext Hardened & Optimized)

**Feature**: `005-harden-optimize-dnsctl` | **Date**: 2026-12-16

## Commands & Flags

| Command | Arguments / Flags | Description |
|---------|-------------------|-------------|
| `dnsctl on` / `dns-on` | `[--no-verify] [-h\|--help]` | Enable saved custom DNS (defaults to `cloudflare`). Skips lookup check if `--no-verify` is passed. |
| `dnsctl off` / `dns-off` | `[-h\|--help]` | Remove custom DNS and restore exact prior per-family/backend DNS. |
| `dnsctl set` / `dns-set` | `[--no-verify] <server\|preset> [server...] \| [-h\|--help]` | Validate and save servers/preset; if active, apply and verify (unless `--no-verify`) atomically with config persistence. |
| `dnsctl status` / `dns-status` | `[-h\|--help]` | Output 4-line status (`Custom DNS`, `Servers`, `Manager`, `Lookup`). |
| `dnsctl presets` | `[-h\|--help]` | List built-in presets and their DNS server IP addresses. |

## Environment Variables

- `DNSCTL_TEST_DOMAIN`: Domain name used for DNS lookup verification (default: `example.com`).
- Existing test/override variables preserved (`DNSCTL_ROOT`, `DNSCTL_DATA_DIR`, `DNSCTL_SKIP_ELEVATION`, `DNSCTL_BIN_DIR`, `DNSCTL_INSTALL_DIR`).

## Exit Codes (Unchanged)

| Code | Constant | Meaning |
|------|----------|---------|
| `0` | Success | Command completed |
| `1` | `EXIT_USAGE` | Invalid flag or unknown subcommand |
| `2` | `EXIT_NOSUDO` / `EXIT_NOADMIN` | Privilege elevation unavailable or cancelled |
| `3` | `EXIT_NOMGR` | No supported DNS manager / active default-route adapter |
| `4` | `EXIT_INVALID` | Invalid IP address or unknown preset |
| `5` | `EXIT_NOARGS` | Missing required server/preset argument |
| `6` | `EXIT_LOCKED` | Concurrent `dnsctl` instance holds lock |
| `7` | `EXIT_BACKEND` | Backend apply/restore failure |
| `8` | `EXIT_LOOKUP` | DNS lookup verification failed (rolled back) |
| `9` | `EXIT_SIGNAL` | Interrupted by signal (rolled back, Linux) |
| `10` | `EXIT_ABORT` | File I/O or lock creation failure |
