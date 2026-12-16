# Implementation Plan: Architecture & Reliability Fixes

**Branch**: `009-architecture-reliability-fixes` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/009-architecture-reliability-fixes/spec.md)

**Input**: Feature specification from `/specs/009-architecture-reliability-fixes/spec.md`

## Summary

Harden and simplify `dnsctl` across Linux and Windows while keeping `dns-set` (save user's custom DNS) strictly separate from `dns-on` (enable saved DNS):
1. Keep `ROLLBACK_ARMED=1` across `cmd_set` config persistence on Linux so signals during save roll back applied DNS.
2. Fix `verify_lookup` to probe through the active system resolver instead of bypassing it with `dig @$server`, cap `dns-status` lookup at 1 second, and add `dns-status --fast`.
3. Consolidate Linux backend operations behind a clean `backend_*` seam, handle `systemd-resolved` active-route interface switches, and eliminate duplicated state paths in `linux/uninstall.sh`.
4. Fix Windows adapter-switch `state.json` desync on failed switches and unify `Apply-AdapterDns` / `Restore-AdapterDns` into one helper.
5. Drive preset listings/help and common CLI flag parsing from a single source of truth on each platform.

## Technical Context

**Language/Version**: Bash 4+ (Linux), PowerShell 5.1+ (Windows 11)  
**Primary Dependencies**: Zero external runtime dependencies; standard OS tools (`flock`, `timeout`, `getent`, `ip`, `resolvconf`/`nmcli`/`resolvectl` on Linux; `NetTCPIP`/`DnsClient` on Windows)  
**Storage**: File-based config and runtime state (`/etc/dnsctl.conf`, `/run/dnsctl.resolved.state`, `/etc/NetworkManager/conf.d/99-dnsctl.conf` on Linux; `%ProgramData%\dnsctl\{config,state}.json` on Windows)  
**Testing**: Isolated mock-root Bash suite (`linux/tests/test_dnsctl.sh`) and mocked PowerShell suite (`windows/tests/test_dnsctl.ps1`)  
**Target Platform**: Linux (Debian/systemd/NetworkManager/openresolv) and Windows 11  
**Project Type**: CLI  
**Performance Goals**: `dns-status` lookup bounded to ≤1s (instant with `--fast`)  
**Constraints**: Zero new dependencies; `dns-set` and `dns-on` remain separate commands; no weakening of custom DNS setting  
**Scale/Scope**: ~1,800 lines across 2 main CLI scripts, installers/uninstallers, and 2 test suites

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is an unfilled template; no project-specific constitution gates restrict this plan. Design adheres to simplicity, zero-dependency, and test-first verification principles.

## Project Structure

### Documentation (this feature)

```text
specs/009-architecture-reliability-fixes/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/
│   └── cli-contract.md  # Phase 1 output
└── tasks.md             # Phase 2 output (created by /speckit-tasks)
```

### Source Code (repository root)

```text
linux/
├── bin/dnsctl           # Linux CLI implementation
├── uninstall.sh         # Linux uninstaller
└── tests/test_dnsctl.sh # Isolated mock-root test suite

windows/
├── bin/dnsctl.ps1       # Windows 11 CLI implementation
└── tests/test_dnsctl.ps1 # Isolated mock PowerShell test suite
```

**Structure Decision**: Direct in-place edits to the existing single-file Linux Bash CLI, Linux uninstaller, Windows PowerShell CLI, and their respective test suites. No new abstractions, wrappers, or dependencies introduced.

## Complexity Tracking

No constitution violations.
