# Implementation Plan: Cross-Platform `dnsctl` (Linux & Windows 11)

**Branch**: `003-cross-platform-dnsctl` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/003-cross-platform-dnsctl/spec.md)

**Input**: Feature specification from `/specs/003-cross-platform-dnsctl/spec.md`

## Summary

Separate `dnsctl` cleanly into independent `linux/` and `windows/` modules while providing a single OS-detecting `curl` installation entry point (`/install`) at the repository root. Both platforms expose identical commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`, `dnsctl`), identical presets (`cloudflare`, `google`, `quad9`), non-elevated status reporting, single-instance locking, lookup verification, and exact rollback to prior DNS state (including automatic/DHCP vs static restoration on Windows 11) with zero external runtime dependencies.

## Technical Context

**Language/Version**:
- Linux: `bash` (4.0+, existing)
- Windows 11: Windows PowerShell `5.1+` (built-in) + `.cmd` wrappers
- Root entry point: POSIX `bash` / Windows `cmd.exe` polyglot

**Primary Dependencies**:
- Linux: `openresolv` (`resolvconf`) or `NetworkManager` (`nmcli`), `flock`, `getent`, `sudo` (zero new dependencies)
- Windows 11: Built-in `NetTCPIP` (`Get-NetRoute`, `Get-NetIPConfiguration`) and `DnsClient` (`Get-DnsClientServerAddress`, `Set-DnsClientServerAddress`, `Resolve-DnsName`, `Clear-DnsClientCache`), `.NET` `System.Threading.Mutex`

**Storage**:
- Linux: `/etc/dnsctl.conf` (key-value), `/run/dnsctl.lock`
- Windows 11: `%ProgramData%\dnsctl\config.json` (saved servers), `%ProgramData%\dnsctl\state.json` (exact prior DHCP/static snapshot)

**Testing**:
- Linux: `bash linux/tests/test_dnsctl.sh` (isolated `DNSCTL_ROOT` mock-root, 76+ tests)
- Windows 11: `windows/tests/test_dnsctl.ps1` (isolated PowerShell mock-cmdlet tests, zero host adapter changes)

**Target Platform**: Linux (Debian/systemd/NM/openresolv) & Windows 11 (CMD, PowerShell, Windows Terminal, Git Bash)

**Project Type**: CLI tool (cross-platform, zero-dependency system scripts)

**Performance Goals**: `dns-status` completes in <4s without elevation; installation completes in <15s.

**Constraints**: Zero external runtimes (no Python/Node/Go binary needed); no shared runtime code between Linux and Windows; existing 76 Linux tests must remain 100% passing.

**Scale/Scope**: Single-workstation DNS switcher; ~350 lines Linux script, ~250–300 lines Windows PowerShell script, ~40 lines root polyglot installer.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` is currently an unpopulated template; no custom project gates are violated.
- **Core alignment**: Simplicity first (no unnecessary abstraction layers), strict CLI parity across platforms, isolated testability without mutating host state, and exact rollback safety.
- **Post-Phase 1 re-check**: Passed. Linux and Windows 11 remain completely decoupled, with unified CLI and installer contracts.

## Project Structure

### Documentation (this feature)

```text
specs/003-cross-platform-dnsctl/
├── plan.md              # This file (/speckit-plan output)
├── research.md          # Phase 0 architectural decisions
├── data-model.md        # Config, Windows state snapshot, presets
├── quickstart.md        # End-to-end validation guide
└── contracts/
    ├── cli-contract.md        # Unified commands, status output, exit codes
    └── installer-contract.md  # OS-detecting curl entry point & uninstall
```

### Source Code (repository root)

```text
dnsctl/
├── install                    # Single polyglot OS-detecting curl entry point (Linux & Windows 11)
├── README.md                  # Updated install & usage docs for Linux + Windows 11
├── linux/
│   ├── bin/
│   │   └── dnsctl             # Linux DNS switcher (moved/preserved from bin/dnsctl)
│   ├── install.sh             # Linux installer
│   ├── uninstall.sh           # Linux uninstaller
│   └── tests/
│       └── test_dnsctl.sh     # Linux isolated mock-root test suite
└── windows/
    ├── bin/
    │   └── dnsctl.ps1         # Windows 11 DNS switcher (PowerShell 5.1+)
    ├── wrappers/
    │   ├── dnsctl.cmd         # Wrapper calling dnsctl.ps1
    │   ├── dns-on.cmd         # Wrapper calling dnsctl.ps1 on
    │   ├── dns-off.cmd        # Wrapper calling dnsctl.ps1 off
    │   ├── dns-set.cmd        # Wrapper calling dnsctl.ps1 set
    │   └── dns-status.cmd     # Wrapper calling dnsctl.ps1 status
    ├── install.ps1            # Windows 11 installer (PATH + wrappers + uninstall copy)
    ├── uninstall.ps1          # Windows 11 uninstaller (runs dns-off first, cleans PATH & files)
    └── tests/
        └── test_dnsctl.ps1    # Isolated Windows 11 mock test suite
```

**Structure Decision**: Two completely independent platform directories (`linux/` and `windows/`) under the repository root, joined only by a tiny OS-detecting `install` script at the root and unified CLI/installer contracts.

## Complexity Tracking

No constitution violations or unjustified complexity.
