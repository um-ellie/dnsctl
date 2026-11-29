# Implementation Plan: dnsctl System DNS Switcher

**Branch**: `001-dnsctl-switcher` | **Date**: 2026-11-29 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dns-changer/specs/001-dnsctl-switcher/spec.md)

**Input**: Feature specification from `/specs/001-dnsctl-switcher/spec.md`

## Summary

`dnsctl` is a compact, single-file POSIX-friendly Bash CLI tool (~under 300 lines) for Debian 13 (KDE) that toggles system-wide custom DNS on and off (`dns-on`, `dns-off`, `dns-set`, `dns-status`). It detects `openresolv` first and `NetworkManager` second behind a small three-function backend interface (`backend_apply`, `backend_remove`, `backend_status`), persists settings and presets in `/etc/dnsctl.conf`, verifies resolution with `getent hosts example.com` (rolling back automatically on failure), and ships with one-command `install.sh` / `uninstall.sh` scripts plus a mock-directory Bash test suite.

## Technical Context

**Language/Version**: Bash 5.x (POSIX-friendly Bash; default `/bin/bash` on Debian 13)
**Primary Dependencies**: Built-in Debian 13 utilities only (`bash`, `coreutils` (`timeout`, `mktemp`, `mv`), `libc-bin` (`getent`), `sudo`/`pkexec`, `openresolv` (`resolvconf`) or `NetworkManager` (`nmcli`))
**Storage**: Single human-readable `KEY=VALUE` file `/etc/dnsctl.conf` (`SERVERS`, `PERSIST`, `PRESET_*`) plus backend-managed runtime files (`/run/resolvconf/interfaces/dnsctl` or `/etc/NetworkManager/conf.d/99-dnsctl.conf`)
**Testing**: Plain Bash test script (`tests/test_dnsctl.sh`) executing backend and CLI flows against a temporary mock root (`DNSCTL_ROOT`) and mock `PATH` shims (no real system changes, no extra test frameworks)
**Target Platform**: Debian 13 (Trixie) KDE desktop workstation
**Project Type**: Single-user system CLI utility
**Performance Goals**: `< 1s` execution for all commands under normal operation (lookup verification bounded by `timeout 2`)
**Constraints**: Single script `< ~300` lines; zero third-party packages; English-only code, comments, help, and output; strict scope exclusion (no DoH/DoT, GUI, caching, ad-blocking, per-app DNS, or non-Debian support)
**Scale/Scope**: Single workstation, single power-user, 4 primary symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`) + `dnsctl` + `install.sh` + `uninstall.sh` + `tests/test_dnsctl.sh`

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` currently contains the unratified template placeholders, so no custom organizational gates are active.
- Evaluated against core user constraints (single-script simplicity `< ~300` lines, zero external dependencies, safe idempotency, strict scope bounds, non-destructive mock testing): **PASS** (pre-research and post-design).

## Project Structure

### Documentation (this feature)

```text
specs/001-dnsctl-switcher/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output (/speckit-plan command)
├── data-model.md        # Phase 1 output (/speckit-plan command)
├── quickstart.md        # Phase 1 output (/speckit-plan command)
├── contracts/           # Phase 1 output (/speckit-plan command)
│   └── cli-contract.md
└── tasks.md             # Phase 2 output (/speckit-tasks command - NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
bin/
└── dnsctl               # Main script (<300 lines), installed to /usr/local/bin/dnsctl

systemd/
└── dnsctl.service       # Optional tiny boot-sync unit for --persist / non-persist cleanup

install.sh               # Single-command installer (/usr/local/bin/dnsctl + symlinks + /etc/dnsctl.conf + systemd unit)
uninstall.sh             # Single-command uninstaller (runs dns-off if active, removes all installed files)

tests/
└── test_dnsctl.sh       # Plain Bash unit & integration tests using mock root + mock CLI shims
```

**Structure Decision**: Minimal flat repository matching a single-script Linux utility: `bin/dnsctl` holds all CLI, validation, config, and backend logic (`backend_apply`, `backend_remove`, `backend_status`); root-level `install.sh` and `uninstall.sh` provide one-command setup and clean removal; `systemd/dnsctl.service` is an optional 9-line unit installed only when `systemctl` is present to enforce `PERSIST=yes|no` across reboots consistently on both `openresolv` and `NetworkManager`; `tests/test_dnsctl.sh` tests everything safely via `DNSCTL_ROOT` and mock binaries.

## Complexity Tracking

No constitution violations or unjustified complexity introduced.
