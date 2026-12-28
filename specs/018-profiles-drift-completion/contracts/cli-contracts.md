# CLI Contracts: Profiles, Drift, Version & Completion

**Feature**: `018-profiles-drift-completion`
**Date**: 2026-12-29

## Commands & Flags

- `dns --version` / `dns -V`: Prints `dns v1.0.0` and exits `0`.
- `dns set [--no-verify] <ip|preset> [ip...]`: Saves default `SERVERS="..."` (existing behavior).
- `dns set [--no-verify] <name> <ip|preset> [ip...]`: Saves `PROFILE_<name>="..."`. `<name>` must match `^[A-Za-z][A-Za-z0-9_-]*$` and not match any preset name. Mistyped IPs fail with exit `4`.
- `dns on [--no-verify] [name]`: Activates default servers (no `name`) or saved profile `name`. Unknown profile fails with exit `5` without prompting `sudo`.
- `dns profiles [list]`: Lists saved profiles and their servers (read-only, no `sudo`).
- `dns profiles rm <name>`: Removes saved profile `<name>` (preserves `SERVERS` and other profiles). Missing profile exits `1`.
- `dns status [--fast]`: When `on` and active non-stub servers differ as a set from expected override servers, emits `[WARN] DNS drift detected! Expected: <expected> | Actual: <actual>`. Strictly read-only.
- `dns completion bash`: Outputs Bash completion script for commands, options, presets, and saved profile names.

## Install / Uninstall Completion Contract

- `linux/install.sh`: Writes `${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion/completions/dns` (`0644`). Edits 0 shell rc files.
- `uninstall` / `dns uninstall`: Removes that completion file without touching unrelated files in the directory.
