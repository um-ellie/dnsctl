# Implementation Plan: Fix State Reporting, Elevation, Lookup, and Interruption Reliability

**Branch**: `016-fix-state-reliability` | **Date**: 2026-12-29 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/016-fix-state-reliability/spec.md`

## Summary

Fix four correctness and reliability bugs in `linux/bin/dns` so reported state always matches the real system state: (1) check all supported DNS managers in `dns off`, `dns status`, and `dns uninstall` with honest failure/recovery output; (2) forward only allowlisted tool environment variables (`DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, `DNS_ROOT`) across `sudo` re-exec; (3) verify configured servers directly with optional `dig` (succeeding if at least one answers), fall back to system lookup with an explicit "indirect" note when `dig` is absent, and use a 3-second default timeout; (4) report honestly on signal interruption and rollback failure (nothing changed vs restored vs restore failed + manual recovery command). Add regression tests for every problem in `linux/tests/test_dns.sh` and update the Linux docs.

## Technical Context

**Language/Version**: Pure Bash (`#!/usr/bin/env bash`, `set -euo pipefail`, Bash 4+)
**Primary Dependencies**: Existing coreutils (`flock`, `timeout`, `getent`, `sudo`). Optional: `dig`, `openresolv`, `NetworkManager`, `systemd-resolved`. Zero new mandatory dependencies.
**Storage**: No new persistent files.
**Testing**: Isolated mock-root test suite (`linux/tests/test_dns.sh`); never touches host DNS settings.
**Target Platform**: Linux only.
**Constraints**: Pure Bash, `dig` stays optional, no VPN-product-specific code/wording, all code and comments in English.
**Scale/Scope**: 4 files modified (`linux/bin/dns`, `linux/tests/test_dns.sh`, `docs/linux.md`, `docs/linux.fa.md`).

## Constitution Check

- Pure Bash, no new mandatory dependencies (`dig` optional): **PASS**
- User-local install only, no new persistent files: **PASS**
- No VPN-product-specific code or wording: **PASS**
- All code and comments in English: **PASS**
- Regression tests written to fail before the fix and pass after: **PASS**

## Project Structure

```text
specs/016-fix-state-reliability/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── cli-contracts.md
└── checklists/
    └── requirements.md

linux/
├── bin/dns                  # Single-source CLI fixes for all 4 problems
└── tests/test_dns.sh        # Existing tests + 4 regression test groups
docs/
├── linux.md                 # Updated English guide
└── linux.fa.md              # Updated Persian guide
```

## Phase Breakdown

### Phase 0 & 1 (Complete)
- Design decisions in [research.md](research.md), entities in [data-model.md](data-model.md), CLI contracts in [contracts/cli-contracts.md](contracts/cli-contracts.md), validation steps in [quickstart.md](quickstart.md).

### Phase 2: Implementation Strategy (TDD-ordered for `/speckit-tasks` & `/speckit-implement`)
1. Add regression tests for all 4 problems to `linux/tests/test_dns.sh` and confirm they fail against the current `linux/bin/dns`.
2. Implement fixes 1–4 cleanly in `linux/bin/dns`.
3. Run `bash linux/tests/test_dns.sh` and confirm all regression tests and existing tests pass.
4. Update `docs/linux.md` and `docs/linux.fa.md` to reflect the new behavior.
5. Run `bash -n` and full test suite.

## Complexity Tracking

No constitution violations; minimal, focused edits in a single source file (`linux/bin/dns`).
