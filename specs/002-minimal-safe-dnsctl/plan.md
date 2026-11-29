# Implementation Plan: Minimal Safe dnsctl Refactor

**Branch**: `002-minimal-safe-dnsctl` | **Date**: 2026-11-29 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/spec.md)

**Input**: Feature specification from [specs/002-minimal-safe-dnsctl/spec.md](file:///home/ellie/Documents/Projects/dns-changer/specs/002-minimal-safe-dnsctl/spec.md)

## Summary

Refactor `dnsctl` into a minimal, ultra-safe, single-file Bash CLI utility (~250 lines at most, prioritizing readability and safety over line count) supporting `dns-on`, `dns-off`, `dns-set`, and `dns-status` on Debian 13 (KDE) with `openresolv` and `NetworkManager`. Remove `systemd/dnsctl.service`, `boot-sync`, `--persist`, custom preset management (`--save`, `--delete`, `--list`), `pkexec`, and production test hooks (`DNSCTL_SYSFS_NET`, `DNSCTL_TEST_DOMAIN`, `DNSCTL_TEST_ELEVATE`, `DNSCTL_LIB_ONLY`), leaving only `DNSCTL_ROOT` for isolated mock testing. Harden runtime safety with `0600` `flock` locking in `/run`, exact previous-state capture and rollback (fixing the bug where active servers `A` were not restored on failed changes), 3-retry lookup verification (`timeout 3 getent hosts example.com`), atomic `0644` config writes, `INT`/`TERM`/`HUP`/`EXIT` signal cleanup traps, `sudo`-only auto-elevation, and distinct non-zero exit codes for every error category.

## Technical Context

**Language/Version**: Bash 5.x (`/usr/bin/env bash`, `set -euo pipefail`, zero `eval`, fully quoted expansions)
**Primary Dependencies**: Default Debian 13 KDE utilities (`bash`, `coreutils` [`mktemp`, `mv`, `chmod`, `chown`, `timeout`], `util-linux` [`flock`], `libc-bin` [`getent`], `sudo`) plus `openresolv` (`resolvconf`) or `NetworkManager` (`nmcli`); `shellcheck` for static verification
**Storage**: Single root-owned (`0644`) config file `${DNSCTL_ROOT}/etc/dnsctl.conf` (`SERVERS="..."`), mode-`0600` lock file `${DNSCTL_ROOT}/run/dnsctl.lock`, and backend-managed runtime state (`resolvconf` interface `dnsctl` or `${DNSCTL_ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf`)
**Testing**: Self-contained Bash test script (`tests/test_dnsctl.sh`) using only `DNSCTL_ROOT` and `PATH`-prepended mock shims (`resolvconf`, `nmcli`, `getent`, `sudo`, optional `flock` lock-holder subprocess), with zero host modifications
**Target Platform**: Debian 13 (Trixie) KDE workstation
**Project Type**: Single-user system CLI utility
**Performance Goals**: Immediate local operations (`< 1s` normal path; lookup verification bounded by 3 attempts of `timeout 3` with `1s` retry delay)
**Constraints**: `bin/dnsctl` `<= ~250` lines (readable, short clear functions with brief comments, no code golfing), `shellcheck` 0 warnings, English-only text, exact state rollback on any failure or signal, 4-line `dns-status` without root
**Scale/Scope**: 1 primary script (`bin/dnsctl`), minimal `install.sh` & `uninstall.sh`, concise `README.md`, 1 isolated mock-root test suite (`tests/test_dnsctl.sh`); `systemd/` removed

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` contains uncustomized template placeholders; no custom organizational constitution gates are defined.
- Checked against explicit project design principles in `spec.md` (simplicity & readability `<= ~250` lines, safety-first rollback/locking/traps, zero non-default dependencies, non-root 4-line `dns-status`, isolated `DNSCTL_ROOT` testing): **PASS** (pre-research and post-Phase 1 design).

## Project Structure

### Documentation (this feature)

```text
specs/002-minimal-safe-dnsctl/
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
└── dnsctl               # Main readable Bash script (<= ~250 lines), installed to /usr/local/bin/dnsctl

install.sh               # Bare-minimum installer: copy bin/dnsctl, create 4 symlinks, create /etc/dnsctl.conf
uninstall.sh             # Bare-minimum uninstaller: run dns-off first, remove installed binary, symlinks, config
README.md                # Short docs: install, uninstall, usage, built-in presets, network hooks, tests

tests/
└── test_dnsctl.sh       # Mock-root test suite (DNSCTL_ROOT + PATH shims), zero host side effects
```

*(Note: `systemd/dnsctl.service` and `systemd/` directory will be removed during implementation.)*

**Structure Decision**: Flat, minimal single-script repository. `bin/dnsctl` contains cleanly separated functions (`die`, IP validators, resilient `read_conf`, atomic `write_atomic`, `detect_backend`, `backend_apply`/`backend_remove`/`backend_status`/`backend_active_servers`, `rollback`, `verify_lookup`, `acquire_lock`, `cmd_on`/`cmd_off`/`cmd_set`/`cmd_status`, `maybe_elevate`, `main`). `install.sh` and `uninstall.sh` perform only the exact file operations required, and `tests/test_dnsctl.sh` exercises every flow end-to-end against `DNSCTL_ROOT`.

## Complexity Tracking

No constitution violations or unjustified complexity introduced.
