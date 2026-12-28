# Implementation Plan: Architecture Deepening and Consistency Improvements

**Branch**: `014-architecture-deepening` | **Date**: 2026-12-28 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/014-architecture-deepening/spec.md`

## Summary

Deepen `dnsctl`'s Linux Bash architecture across four targeted improvements while preserving 100% compatibility with the existing CLI, installer, and `curl | bash` standalone contracts:
1. Consolidate duplicated uninstall logic, `resolve_invoker_home`, `is_openresolv_available`, and the artifact inventory into a single canonical source (`linux/lib/shared.sh`) deterministically synced into standalone `linux/bin/dns`, `linux/uninstall.sh`, and `linux/install.sh` via `linux/scripts/sync-shared.sh` (verified by `--check` in tests).
2. Collapse the 7 shallow backend forwarding functions into a single `backend_op` seam with lookup verification inside each adapter so `cmd_status` and `apply_transaction` share identical lookup semantics without leaking `$BACKEND`.
3. Centralize elevation, locking, path re-initialization, prior-state snapshotting, signal-safe rollback, and post-apply persistence behind `enter_mutation_context` and `run_apply_transaction` so `cmd_on`, `cmd_off`, and active `cmd_set` follow one invariant sequence.
4. Parameterize `setup_env` in `linux/tests/test_dns.sh` by backend and close untested failure seams (signal rollback, `systemd-resolved` interface switching, malformed configs, uninstall parity, sync drift). Keep root `install` and `uninstall` launchers intentionally independent.

## Technical Context

**Language/Version**: Bash 4+ (Linux)  
**Primary Dependencies**: Standard POSIX/Linux CLI utilities (`getent`, `flock`, `timeout`, `mktemp`, `stat`, `install`, `rm`, `rmdir`, `readlink`, `grep`, `awk`, `sed`, `sudo`, `curl` for remote bootstrap)  
**Storage**: Per-user Home config (`${XDG_CONFIG_HOME:-~/.config}/dns/config`), runtime state/locks under `/run/`, manager drop-ins under `/etc/NetworkManager/conf.d/`  
**Testing**: Isolated mock-root Bash test suite (`linux/tests/test_dns.sh`, 140 baseline assertions) + `bash -n` syntax checks + `sync-shared.sh --check`  
**Target Platform**: Linux (openresolv, NetworkManager, systemd-resolved)  
**Project Type**: Standalone CLI tool & installer/uninstaller scripts  
**Performance Goals**: Instantaneous CLI routing; `dns status --fast` skips lookup; lookup timeout capped at `1s` per attempt  
**Constraints**: Zero extra runtime dependencies; `linux/bin/dns`, `linux/uninstall.sh`, `install`, and `uninstall` must remain standalone and `curl | bash` compatible; zero modifications to host system during tests  
**Scale/Scope**: ~2,000 lines across 6 existing source/test scripts + 2 small maintainer-side files (`linux/lib/shared.sh`, `linux/scripts/sync-shared.sh`)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` currently contains unfilled template placeholders (no project-specific ratified rules).
- Standard engineering gates verified:
  - Minimal scope: no speculative frameworks, no runtime package dependencies.
  - Standalone contract preserved: `curl | bash` fetches the exact same files with zero extra network requests.
  - Test-verified: every refactoring step keeps all 140 baseline tests passing plus new parity/failure-seam tests.
- **Gate status**: PASS (pre-design and post-design).

## Project Structure

### Documentation (this feature)

```text
specs/014-architecture-deepening/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── internal-architecture-contract.md
├── checklists/
│   └── requirements.md
└── tasks.md             # Created by /speckit-tasks
```

### Source Code (repository root)

```text
install                  # Unchanged independent remote/local install launcher
uninstall                # Unchanged independent remote/local uninstall launcher
linux/
├── lib/
│   └── shared.sh        # NEW: canonical artifact inventory, resolve_invoker_home, openresolv detection, run_uninstall
├── scripts/
│   └── sync-shared.sh   # NEW: deterministic block sync + --check drift guard
├── install.sh           # UPDATED: generated legacy artifact inventory block
├── uninstall.sh         # UPDATED: thin standalone wrapper embedding generated shared block
├── bin/
│   └── dns              # UPDATED: embedded shared block, deep backend_op seam, unified mutation transaction
└── tests/
    └── test_dns.sh      # UPDATED: parameterized setup_env, sync check, parity & failure-seam tests
```

**Structure Decision**: Keep the existing `linux/` layout intact and add only `linux/lib/shared.sh` (single source of truth) and `linux/scripts/sync-shared.sh` (sync/drift checker). Neither file is required at runtime by end users, preserving exact standalone distribution.

## Complexity Tracking

No constitution violations. The single-source sync mechanism is the simplest way to eliminate ~250 lines of duplicated Bash without breaking standalone `curl | bash` execution or missing-binary recovery.
