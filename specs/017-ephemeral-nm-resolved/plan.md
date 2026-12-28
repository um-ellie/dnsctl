# Implementation Plan: Ephemeral NetworkManager Overrides & Reliable `systemd-resolved` Mode

**Branch**: `017-ephemeral-nm-resolved` | **Date**: 2026-12-29 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/017-ephemeral-nm-resolved/spec.md`

## Summary

Move NetworkManager overrides to ephemeral `/run/NetworkManager/conf.d/99-dns.conf` with safe marker-checked cleanup/migration of old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` files (never touching unmanaged files or symlinks), harden `systemd-resolved` mode to route all queries via `~.` and `default-route yes`, show real upstream DNS servers instead of `127.0.0.53` in `dns status`, snapshot and restore exact prior link settings on `off`/rollback (reporting honestly with a recovery command if restoration cannot be guaranteed), document the Home+`sudo` security trade-off across all 4 docs, and add a real-system manual test checklist (including reboot behavior) plus full mock tests.

## Technical Context

**Language/Version**: Pure Bash (`#!/usr/bin/env bash`, `set -euo pipefail`, Bash 4+)
**Primary Dependencies**: Existing coreutils and optional `NetworkManager` (`nmcli`), `systemd-resolved` (`resolvectl`), `openresolv` (`resolvconf`), `dig`. No new mandatory dependencies.
**Storage**: Home directory only for executable (`~/.local/bin/dns`) and config (`${XDG_CONFIG_HOME:-~/.config}/dns/config`); ephemeral `/run` only for active overrides/state/lock.
**Testing**: Isolated mock-root test suite (`linux/tests/test_dns.sh`); never touches host DNS settings.
**Constraints**: Pure Bash, no new mandatory dependencies, no permanent system services or hooks, all code and comments in English.
**Scale/Scope**: 6 files modified (`linux/bin/dns`, `linux/tests/test_dns.sh`, `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`).

## Constitution Check

- Pure Bash, no new mandatory dependencies: **PASS**
- No permanent system services or hooks: **PASS**
- Home-only executable & user config: **PASS**
- All code and comments in English: **PASS**
- Mock-based tests + real-system manual checklist included: **PASS**

## Project Structure

```text
specs/017-ephemeral-nm-resolved/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── cli-contracts.md
└── checklists/
    └── requirements.md

linux/
├── bin/dns                  # Ephemeral NM + migration + hardened systemd-resolved
└── tests/test_dns.sh        # Updated NM/resolved mocks + new requirement tests
README.md                    # Security trade-off + ephemeral NM note
README.fa.md                 # Persian mirror
docs/linux.md                # Full technical update + manual test checklist
docs/linux.fa.md             # Persian mirror
```

## Phase Breakdown

### Phase 0 & 1 (Complete)
- Design decisions in [research.md](research.md), entities in [data-model.md](data-model.md), contracts in [contracts/cli-contracts.md](contracts/cli-contracts.md), validation in [quickstart.md](quickstart.md).

### Phase 2: Implementation Strategy
1. Update `linux/bin/dns`:
   - Move `NM_DIR` / `NM_DROPIN` to `/run/NetworkManager/conf.d`, add `OLD_NM_DROPIN`, `NM_MARKER`, `is_managed_nm_dropin`, and `cleanup_old_etc_nm_dropin` across `on`, `off`, `uninstall`, and `list_active_backends`.
   - Note ephemeral `/run/NetworkManager/conf.d` reboot behavior in `cmd_status`.
   - Update `_backend_resolved` to capture/preserve/restore `PREV_DNS`, `PREV_DOMAINS`, `PREV_DEFAULT_ROUTE`, apply `domain ~.` and `default-route yes`, and fail honestly with recovery command if restoration cannot be guaranteed.
   - Update `cmd_status` to filter `127.0.0.53`/`127.0.0.54` and show real upstream servers.
2. Update `linux/tests/test_dns.sh` with updated mocks and tests for every requirement (including migration and unmanaged file preservation).
3. Update `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md` (security trade-off, ephemeral NM, `systemd-resolved`, and manual test checklist).
4. Run `bash -n` and `bash linux/tests/test_dns.sh`.

## Complexity Tracking

No constitution violations; minimal, focused edits with zero new files or system hooks.
