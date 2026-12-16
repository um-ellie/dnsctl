# Implementation Plan: Harden dnsctl Reliability and Status UX

**Branch**: `008-harden-dnsctl-reliability` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/008-harden-dnsctl-reliability/spec.md)  
**Input**: Feature specification from `/specs/008-harden-dnsctl-reliability/spec.md`

## Summary

Harden `dnsctl` across Linux (`bash`) and Windows (`PowerShell`) without adding runtime dependencies or changing the core separation of commands (`dns-set` only saves DNS configuration; `dns-on` always activates DNS):
1. Fix Windows `Cmd-Set` config-write rollback and stale default-route adapter handling in `Invoke-ApplyAndVerify`.
2. Fix Linux `systemd-resolved` partial-apply rollback when `RESOLVED_STATE` write fails, remove redundant `_CACHED_RC_*` global cache, and extract a `read_kv` helper for duplicated key-value parsing loops.
3. Add single-attempt lookup support (`-Attempts 1`) for Windows `Cmd-Status`, simplify IPv4/IPv6 validation on Windows (using `IPAddress::TryParse` + strict leading-zero check) and Linux (`is_valid_ipv6`), and surface `Saved` custom DNS servers in `dns-status`.
4. Harden `windows/install.ps1` wrapper generation, `linux/uninstall.sh` cleanup of `/etc/NetworkManager/conf.d/99-dnsctl.conf`, and `Invoke-Elevated` quote escaping and exit-code parsing.

## Technical Context

**Language/Version**: Bash (Linux CLI/tests, `#!/usr/bin/env bash`, `set -euo pipefail`) and PowerShell 5.1+/7+ (`windows/bin/dnsctl.ps1`, `windows/install.ps1`)  
**Primary Dependencies**: Zero third-party dependencies; standard Linux networking/system tools (`resolvconf`, `nmcli`, `resolvectl`, `ip`, `getent`, `dig`, `timeout`, `flock`) and built-in Windows `DnsClient` / `NetTCPIP` / `.NET` (`System.Net.IPAddress`) APIs  
**Storage**: Flat config & state files (`${ROOT}/etc/dnsctl.conf`, `${ROOT}/run/dnsctl.resolved.state`, `${ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf` on Linux; `%ProgramData%\dnsctl\config.json` and `state.json` on Windows)  
**Testing**: Bash test suite (`linux/tests/test_dnsctl.sh`, currently 88 passing tests with mocked PATH shims and `DNSCTL_ROOT`); Pester/PowerShell tests (`windows/tests/`)  
**Target Platform**: Linux (openresolv, NetworkManager, systemd-resolved) and Windows 11  
**Project Type**: Cross-platform CLI tool  
**Performance Goals**: `dns-status` completes DNS lookup in a single attempt (eliminating ~700ms+ retry overhead on Windows when DNS is failing/offline)  
**Constraints**: Preserve strict command separation (`dns-set` only saves when off; `dns-on` always activates); preserve atomic file writes, locking, and backwards-compatible config/state schemas  
**Scale/Scope**: Single-host CLI utility (~450 LOC Bash, ~400 LOC PowerShell)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` contains the default uncustomized template. Applying standard project constraints observed in the codebase:
- **Zero external dependencies**: Pass (uses only built-in Bash/coreutils and PowerShell/.NET primitives).
- **Backwards compatibility**: Pass (config/state file formats unchanged; `dns-set` / `dns-on` CLI contract preserved).
- **Test-verified**: Pass (all changes will be covered by unit/integration tests in `linux/tests/test_dnsctl.sh` and Windows tests).

## Project Structure

### Documentation (this feature)

```text
specs/008-harden-dnsctl-reliability/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   └── cli-contract.md
└── tasks.md             # Phase 2 output (/speckit-tasks command - NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
linux/
├── bin/
│   └── dnsctl           # Linux CLI implementation (backend, rollback, IP validation, status)
├── uninstall.sh         # User-local uninstaller (add NM drop-in cleanup)
└── tests/
    └── test_dnsctl.sh   # Linux automated test suite

windows/
├── bin/
│   └── dnsctl.ps1       # Windows CLI implementation (Cmd-Set, Invoke-ApplyAndVerify, Cmd-Status, IP validation, Invoke-Elevated)
├── install.ps1          # Windows installer (direct wrapper generation)
├── wrappers/
│   └── dnsctl.cmd       # Base wrapper template
└── tests/               # Windows automated tests (if present / added)
```

**Structure Decision**: Existing dual-platform layout (`linux/` and `windows/`) is preserved with targeted edits only to the files above.

## Complexity Tracking

No constitution violations or extra architectural layers introduced.
