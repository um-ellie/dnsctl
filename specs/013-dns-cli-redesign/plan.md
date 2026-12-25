# Implementation Plan: Unified `dns` CLI Redesign, Home-First Storage & Verifiable Uninstall

**Branch**: `013-dns-cli-redesign` | **Date**: 2026-12-25 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/013-dns-cli-redesign/spec.md`

## Summary

Redesign `dnsctl` into a single, minimal, transparent `dns` command (`dns on`, `dns off`, `dns set`, `dns status`, `presets`, `uninstall`, `help`) with zero legacy aliases, move all persistent personal DNS configuration to the user's Home directory (`~/.config/dns/config`, zero persistent files in `/etc`), stop silently falling back to public presets when no personal DNS is configured, and ship a self-contained, verified local and remote (`curl | bash`) uninstall flow that fixes every reversion bug in the existing uninstaller and reports incomplete cleanup honestly.

## Technical Context

**Language/Version**: Bash 4+ (CLI, installers, uninstallers, test suite), Markdown (GFM with RTL wrapper for Persian docs)  
**Primary Dependencies**: None (native Linux tools: `openresolv`/`resolvconf`, `NetworkManager`/`nmcli`, `systemd-resolved`/`resolvectl`, `flock`, `timeout`, `getent`, `sudo`, `curl` for remote fetch)  
**Storage**: Per-user config file `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config` (`0600` in `0700` dir); transient lock `/run/dns.lock` (`0600`); transient backend-managed active overrides only while enabled  
**Testing**: Isolated mock-root Bash suite (`linux/tests/test_dns.sh`, replacing `linux/tests/test_dnsctl.sh`), `bash -n` syntax checks, grep audits, and Markdown link verification  
**Target Platform**: Linux only  
**Project Type**: Zero-dependency CLI tool & documentation  
**Performance Goals**: Instant local operations (`dns status --fast`, `dns set` while off, `dns presets`, `dns help` without network probes or `sudo`); bounded 3-attempt lookup verification (`1s` timeout, `0.2s`/`0.5s` backoff) when active  
**Constraints**: Zero background daemons/services, zero shell rc edits, zero persistent files in `/etc`, safe `SUDO_USER` Home resolution with symlink refusal, self-contained `linux/uninstall.sh` independent of installed binary, honest non-zero failure reporting on incomplete uninstall, full EN/FA docs parity  
**Scale/Scope**: 1 file renamed/rewritten (`linux/bin/dnsctl` → `linux/bin/dns`), 1 new root launcher (`uninstall`), 3 scripts updated (`install`, `linux/install.sh`, `linux/uninstall.sh`), 1 test suite renamed/expanded (`linux/tests/test_dnsctl.sh` → `linux/tests/test_dns.sh`), 4 bilingual doc files updated (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- `.specify/memory/constitution.md` is an unfilled template; no project-specific constitution gates restrict this plan.
- **Pre-research gate**: PASS (all 3 critical ambiguities resolved in `/speckit-clarify` with zero remaining `[NEEDS CLARIFICATION]` markers; scope strictly bounded to simplicity, Home-first storage, transparency, and verifiable uninstall).
- **Post-design gate**: PASS (minimal file count, zero new dependencies, clean single-binary layout, explicit CLI & installer contracts, self-contained uninstaller addressing every audited defect, isolated mock-root tests covering parity across both uninstall paths).

## Project Structure

### Documentation (this feature)

```text
specs/013-dns-cli-redesign/
├── spec.md                          # Feature specification (clarified)
├── checklists/
│   └── requirements.md              # Specification quality checklist (16/16)
├── plan.md                          # This file (/speckit-plan output)
├── research.md                      # Phase 0 architecture decisions & uninstall audit
├── data-model.md                    # Phase 1 config, overrides, artifact inventory, states
├── contracts/
│   ├── cli-contract.md              # Phase 1 `dns` CLI contract
│   └── installer-contract.md        # Phase 1 `install`/`uninstall` contract
├── quickstart.md                    # Phase 1 validation guide
└── tasks.md                         # Phase 2 output (/speckit-tasks)
```

### Source Code (repository root)

```text
# New
uninstall                            # Linux-only root uninstaller (local or curl | bash)
linux/bin/dns                        # Redesigned single-command CLI (replaces linux/bin/dnsctl)
linux/tests/test_dns.sh              # Expanded isolated test suite (replaces test_dnsctl.sh)

# Deleted (replaced above)
linux/bin/dnsctl                     # Removed after replacing with linux/bin/dns
linux/tests/test_dnsctl.sh           # Removed after replacing with linux/tests/test_dns.sh

# Modified
install                              # Fetch linux/bin/dns instead of linux/bin/dnsctl; DNS_BASE_URL
linux/install.sh                     # Install only ~/.local/bin/dns; no symlinks; transparent summary + legacy check
linux/uninstall.sh                   # Self-contained reversion for all 3 backends + legacy/temp cleanup + --dry-run + post-uninstall verification
README.md                            # Update to `dns <subcommand>`, Home config, remote/local uninstall, migration note
README.fa.md                         # Symmetric Persian updates preserving RTL/LTR formatting
docs/linux.md                        # Full technical & file-touch guide matching redesigned `dns`
docs/linux.fa.md                     # Symmetric Persian detailed guide

# Preserved unchanged
LICENSE
.gitignore
.specify/
specs/001-* .. specs/012-*
```

**Structure Decision**: Keep the repository's clean root + `linux/` layout so existing repository conventions and the `um-ellie/dnsctl` URL path remain valid, add a single root `uninstall` script mirroring `install`, and replace `dnsctl` runtime/test filenames with `dns` to match the unified CLI cleanly.

## Design Overview

1. **Unified `dns` CLI (`linux/bin/dns`)**:
   - Subcommand-only dispatch (`on`, `off`, `set`, `status`, `presets`, `uninstall`, `help`); no `basename "$0"` symlink dispatch.
   - Safe invoking-user Home config resolution via `SUDO_USER` + `getent passwd`, `0700`/`0600` permissions, symlink refusal, and ownership preservation on elevated writes.
   - Private-DNS-first `dns on` refusal when unset (exit `5`), plus non-blocking advisory note when saving private/loopback IPs.
   - Full `[OK]` / `[SKIP]` / `[WARN]` / `[FAIL]` transparency output listing exact paths, DNS manager, before/after state, rollback outcome, and lookup status.
   - Built-in `dns uninstall [--dry-run]` using the exact same managed/legacy artifact inventory and post-uninstall verification pass.
   - Full details: [contracts/cli-contract.md](contracts/cli-contract.md), [data-model.md](data-model.md).
2. **Installer & Self-Contained Uninstaller (`install`, `linux/install.sh`, `uninstall`, `linux/uninstall.sh`)**:
   - `install` downloads `linux/install.sh` and `linux/bin/dns` (no symlinks created; prints transparent summary and notes legacy files if present).
   - `uninstall` downloads **only** `linux/uninstall.sh` into a temporary directory cleaned on exit, rejecting non-Linux OS cleanly.
   - `linux/uninstall.sh` independently reverts and reloads/reverts `openresolv`, `NetworkManager`, and `systemd-resolved` (for both new and legacy entries), removes all binaries/symlinks/config/locks/temp leftovers, removes empty `$CONFIG_DIR` via `rmdir`, never swallows failures with `|| true`, supports `--dry-run`, verifies complete cleanliness afterward, and exits `1` with exact manual recovery commands if anything remains.
   - Full details: [contracts/installer-contract.md](contracts/installer-contract.md), [research.md](research.md).
3. **Testing & Bilingual Documentation**:
   - Replace `linux/tests/test_dnsctl.sh` with `linux/tests/test_dns.sh` covering all functional requirements, uninstall parity, missing-binary fallback reversion, `SUDO_USER` Home preservation, symlink safety, and edge cases.
   - Update `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` to match 100%, keeping EN/FA symmetry and RTL/LTR integrity.
   - Validation steps: [quickstart.md](quickstart.md).

## Complexity Tracking

No constitution violations.
