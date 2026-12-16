# CLI Contract: dnsctl

**Feature**: `009-architecture-reliability-fixes`  
**Date**: 2026-12-16

## Commands

| Command | Arguments | Behavior | Exit Codes |
|---|---|---|---|
| `dns-set` / `dnsctl set` | `[--no-verify] <server\|preset> [server...]` | Validates & saves servers to config. If currently `on`, applies & verifies with rollback armed through config save. If `off`, saves only. | `0` ok, `1` usage, `2` no root/admin, `4` invalid IP/preset, `5` no args, `6` locked, `7` backend fail, `8` lookup fail, `9` signal (Linux), `10` abort |
| `dns-on` / `dnsctl on` | `[--no-verify]` | Enables custom DNS using saved config (or `cloudflare` if unset). Rejects positional args. | `0` ok, `1` usage, `2` no root/admin, `3` no manager, `6` locked, `7` backend fail, `8` lookup fail, `9` signal (Linux) |
| `dns-off` / `dnsctl off` | *(none)* | Disables custom DNS and restores prior DNS. Idempotent if already `off`. | `0` ok, `1` usage, `2` no root/admin, `3` no manager, `6` locked, `7` backend fail |
| `dns-status` / `dnsctl status` | `[--fast]` | Prints 5-line status (`Custom DNS`, `Servers`, `Saved`, `Manager`, `Lookup`). Lookup capped at 1s; `--fast` skips lookup (`Lookup     : skipped`). | `0` ok, `1` usage |
| `dnsctl presets` | *(none)* | Lists built-in presets from canonical ordered list. | `0` ok, `1` usage |
