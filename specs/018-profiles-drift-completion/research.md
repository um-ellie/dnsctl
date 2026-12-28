# Research: Named Profiles, Drift Detection, Version Flag & Bash Completion

**Feature**: `018-profiles-drift-completion`
**Date**: 2026-12-29

## Decisions

### 1. Single-File Config Storage for Profiles (`PROFILE_<name>`)

- **Decision**: Store named profiles in the existing `${CONFIG_FILE}` alongside `SERVERS="..."` using lines of the form `PROFILE_<name>="<ips>"`. Parse with pure Bash string splitting (never `source`).
- **Rationale**: Zero-migration backwards compatibility for existing `SERVERS="..."` files, supports hyphens and underscores safely in profile names, atomic writes via existing `write_user_config`, and no extra config files or directories.
- **Alternatives considered**:
  - One file per profile under `~/.config/dns/profiles/`: More file I/O and cleanup complexity for a minimal CLI.

### 2. Disambiguating `dns set <name> <ip|preset>...` vs Mistyped IPs

- **Decision**: When 2+ positional arguments are passed to `dns set`:
  - If the first token is a valid IPv4/IPv6 → treat all tokens as default servers.
  - Else if the first token matches `^[A-Za-z][A-Za-z0-9_-]*$` and is not a preset name → treat as profile name and validate the remaining arguments as a single preset or valid IP list.
  - Else → fail with exit `4` (never create a profile).
- **Rationale**: Mistyped IPs (`999.1.1.1`, `01.1.1.1`, `2001:db8:::1`) either fail IP validation or start with a digit/colon, so they are always rejected with `exit 4` and never misinterpreted as profile names.

### 3. Set-Based Read-Only Drift Detection

- **Decision**: In `cmd_status`, when custom DNS is `on`, compare the normalized sorted unique server list of expected override servers against actual non-stub active servers. If both are non-empty and differ, emit `[WARN] DNS drift detected! Expected: <expected> | Actual: <actual>`.
- **Rationale**: Avoids false positives from harmless server reordering or `systemd-resolved` stub addresses (`127.0.0.53`), while honestly warning when another tool changed active DNS servers. Strictly read-only.

### 4. Version String Matching Release Tag

- **Decision**: Add `DNS_VERSION="v1.0.0"` in `linux/bin/dns` (matching `DEFAULT_REF="v1.0.0"` in `install` and `uninstall`). Support `dns --version` and `dns -V` exiting `0`.
- **Rationale**: Keeps CLI version output aligned with the pinned release tag.

### 5. Self-Generated User-Local Bash Completion

- **Decision**: Generate the completion script directly from `dns completion bash` and write it during `linux/install.sh` to `${DNS_COMPLETION_FILE:-${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion/completions/dns}`. Remove it during `run_uninstall` in `linux/bin/dns`.
- **Rationale**: Single source of truth, avoids adding a third file to remote `install` downloads, requires zero edits to `.bashrc`/`.profile`, and never touches unrelated completion files.
