# Implementation Plan: Harden and Optimize dnsctl Reliability, Performance, and Simplicity

**Branch**: `005-harden-optimize-dnsctl` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/005-harden-optimize-dnsctl/spec.md)

**Input**: Feature specification from `/specs/005-harden-optimize-dnsctl/spec.md`

## Summary

Harden and optimize `dnsctl` across Linux (Bash) and Windows 11 (PowerShell) by fixing cross-family IPv4/IPv6 restoration and isolation bugs, synchronizing active DNS changes with config persistence, adding `systemd-resolved` (`resolvectl`) support, making lookup verification direct and configurable (`DNSCTL_TEST_DOMAIN`, `--no-verify`, progressive backoff), caching redundant manager/adapter queries, adding `dnsctl presets` discovery, supporting IPv4-mapped IPv6 validation on Linux, and simplifying Windows wrapper generation and UAC elevation.

## Technical Context

**Language/Version**: Bash 5.x (Linux), PowerShell 5.1+ / Batch `.cmd` (Windows 11)

**Primary Dependencies**:
- Linux: `bash`, `flock`, `timeout`, `getent`, `ip` (standard), plus `openresolv` (`resolvconf`), `NetworkManager` (`nmcli`), or `systemd-resolved` (`resolvectl`)
- Windows: Built-in `DnsClient`, `NetAdapter`, `NetTCPIP` modules

**Storage**:
- Linux: `/etc/dnsctl.conf`, `/run/dnsctl.lock`, `/run/dnsctl.resolved.state`
- Windows: `%ProgramData%\dnsctl\config.json`, `%ProgramData%\dnsctl\state.json`

**Testing**: `linux/tests/test_dnsctl.sh` (Bash mock harness), `windows/tests/test_dnsctl.ps1` (PowerShell mock harness)

**Target Platform**: Linux (Debian 13 / systemd-resolved / NetworkManager / openresolv) and Windows 11

**Project Type**: Cross-platform CLI tool

**Performance Goals**: Failed lookup verification + rollback in < 4 seconds; healthy lookup verification in < 1 second; ≥ 50% reduction in redundant backend/CIM queries per command.

**Constraints**: Zero external runtime dependencies; backward-compatible CLI commands and exit codes `1`–`10`.

**Scale/Scope**: Single-host system-wide DNS switcher (~350–400 LOC per platform script + installers + tests).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` contains the uncustomized template placeholders; no custom project gates are violated.
- **Post-Design Re-check**: Design preserves single-script-per-platform simplicity, zero external dependencies, atomic writes, and full backward compatibility. No complexity violations.

## Project Structure

### Documentation (this feature)

```text
specs/005-harden-optimize-dnsctl/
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
linux/
├── bin/
│   └── dnsctl           # Main Bash CLI (caching, systemd-resolved, --no-verify, presets, IPv6, backoff)
├── install.sh           # User-local installer
├── uninstall.sh         # User-local uninstaller
└── tests/
    └── test_dnsctl.sh   # Linux automated test suite

windows/
├── bin/
│   └── dnsctl.ps1       # Main PowerShell CLI (IPv4/IPv6 restore fix, elevation, caching, --no-verify, presets)
├── wrappers/
│   └── dnsctl.cmd       # Single template wrapper (install.ps1 generates dns-on/off/set/status.cmd)
├── install.ps1          # Windows installer (generates wrapper shortcuts)
├── uninstall.ps1        # Windows uninstaller
└── tests/
    └── test_dnsctl.ps1  # Windows automated test suite
```

**Structure Decision**: Existing two-platform layout (`linux/` and `windows/`) is preserved; `windows/wrappers/` is simplified to a single `dnsctl.cmd` template with shortcut wrappers generated during installation.

## Complexity Tracking

No constitution violations; no extra complexity added (net reduction in wrapper files and redundant queries).
