# Research: Remove Windows Support (Linux-Only)

**Feature**: `012-remove-windows-support`  
**Date**: 2026-12-22

## Inventory of Windows Artifacts & References

A repository-wide audit (excluding `.git/`, `.agents/`, `.specify/`, and historical `specs/`) identified the exact surface to remove or update:

| Category | Path | Finding | Action |
| --- | --- | --- | --- |
| Windows code | `windows/bin/dnsctl.ps1` | PowerShell DNS switcher | Delete |
| Windows installer | `windows/install.ps1` | PowerShell installer | Delete |
| Windows uninstaller | `windows/uninstall.ps1` | PowerShell uninstaller | Delete |
| Windows wrapper | `windows/wrappers/dnsctl.cmd` | CMD wrapper | Delete |
| Windows tests | `windows/tests/test_dnsctl.ps1` | PowerShell mock test suite | Delete |
| Windows docs (EN) | `docs/windows.md` | Windows 11 detailed guide | Delete |
| Windows docs (FA) | `docs/windows.fa.md` | Persian Windows 11 detailed guide | Delete |
| Top-level installer | `install` | Lines 1–12 `CMDBLOCK` Windows batch header; lines 14, 37–42, 44 Windows/cross-platform comments, `MINGW*`/`MSYS*`/`CYGWIN*` case, and error text | Rewrite as Linux-only Bash script |
| Root docs (EN) | `README.md` | Badge, summary, features, requirements, install (CMD/PS/Git Bash/local), uninstall, and Windows doc links | Update to Linux-only |
| Root docs (FA) | `README.fa.md` | Same sections as `README.md` in Persian | Update to Linux-only |
| Linux guide (EN) | `docs/linux.md` | Line 11 describes `install` as `"Polyglot launcher"` | Update to Linux-only installer wording |
| Linux guide (FA) | `docs/linux.fa.md` | Line 13 describes `install` as `"راه‌انداز چندسکویی"` (cross-platform launcher) | Update to Linux-only installer wording |
| Linux tests | `linux/tests/test_dnsctl.sh` | Tests `linux/install.sh` and `linux/uninstall.sh`, but not root `install` | Add isolated `test_root_installer_linux_only()` |

No hidden dotfiles, CI workflows, or files under `linux/` reference Windows (`linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh` are already 100% Linux-only).

## Decisions

### Decision 1: Strip `CMDBLOCK` and make `install` a pure Bash Linux-only installer

- **Decision**: Remove lines 1–12 (`: << 'CMDBLOCK' ... CMDBLOCK`), place `#!/usr/bin/env bash` on line 1, remove the `MINGW*|MSYS*|CYGWIN*` branch, preserve the exact `Linux` branch (local `linux/install.sh` delegation and remote `curl` download into `mktemp -d` with `EXIT` cleanup and `DNSCTL_BASE_URL` override), and change the `*)` fallback error to:
  `Error: Unsupported OS (%s). Only Linux is supported.` with exit code `1`. Keep executable mode (`0755`) and LF line endings.
- **Rationale**: Restores proper Unix shebang detection (`file install` transitions from `ASCII text` to `Bourne-Again shell script`), works cleanly under both `./install` and `curl -fsSL ... | bash`, removes all Windows logic, and satisfies FR-003 through FR-005.
- **Alternatives considered**:
  - *Delete root `install` and tell users to invoke `linux/install.sh`*: Rejected because existing documented `curl -fsSL .../main/install | bash` URLs and local `./install` entry points would break.
  - *Keep `MINGW*`/`MSYS*`/`CYGWIN*` with a custom Windows-specific error*: Rejected because a single `*)` catch-all rejects all non-Linux OSes uniformly (including `MINGW*`, `MSYS*`, `CYGWIN*`, `Darwin`, `FreeBSD`, `unknown`) with zero Windows-specific branches left in code (FR-003).

### Decision 2: Preserve the `linux/` directory layout

- **Decision**: Keep `linux/bin/dnsctl`, `linux/install.sh`, `linux/uninstall.sh`, and `linux/tests/test_dnsctl.sh` in their existing paths.
- **Rationale**: Matches the spec assumption; preserves backward compatibility for existing Linux users and remote install URLs (`$BASE_URL/linux/install.sh`, `$BASE_URL/linux/bin/dnsctl`); minimizes diff and regression risk (FR-010).
- **Alternatives considered**:
  - *Flatten `linux/*` into repository root*: Rejected as out of scope and a breaking change for existing clone scripts and remote `install` consumers.

### Decision 3: Update bilingual docs in place with strict EN/FA parity

- **Decision**: Remove `docs/windows.md` and `docs/windows.fa.md`; edit `README.md` and `README.fa.md` to drop every Windows mention and clearly state Linux-only support (including updating the platform badge to `platform-Linux-blue`); edit `docs/linux.md` (line 11) and `docs/linux.fa.md` (line 13) to replace `"Polyglot launcher"` / `"راه‌انداز چندسکویی"` with `"Linux-only installer"` / `"نصب‌کننده مخصوص لینوکس"`.
- **Rationale**: Keeps English and Persian documentation symmetric, eliminates dangling links and cross-platform wording, and preserves RTL prose with LTR code blocks (FR-006 through FR-009).
- **Alternatives considered**:
  - *Leave `docs/linux.md` / `docs/linux.fa.md` untouched*: Rejected because they still call `install` a polyglot/cross-platform launcher, contradicting FR-007 and SC-002.

### Decision 4: Add an isolated root-installer test to `linux/tests/test_dnsctl.sh`

- **Decision**: Add a self-contained `test_root_installer_linux_only()` function to `linux/tests/test_dnsctl.sh` that executes `"$REPO_DIR/../install"` with a temporary `PATH` containing a stub `uname` (and a failing stub `curl` for non-Linux cases to assert zero network calls):
  - `Linux` (local clone mode into isolated `HOME`) → exits `0`, installs executable `dnsctl` and symlinks.
  - `MINGW64_NT-10.0`, `MSYS_NT-10.0`, `CYGWIN_NT-10.0`, `Darwin`, `FreeBSD`, `unknown` → exits `1`, prints `Only Linux is supported` and the simulated OS name to stderr, does not invoke `curl`, and leaves `$HOME` empty.
- **Rationale**: Currently `linux/tests/test_dnsctl.sh` tests `linux/install.sh` and `linux/uninstall.sh`, but never exercises root `install`. Adding this small, isolated test directly fulfills FR-011 and SC-004 without changing any Linux DNS switching behavior or touching the host.
- **Alternatives considered**:
  - *Ad-hoc manual shell check only*: Rejected because FR-011 calls for automated verification.

### Decision 5: Exclude `.specify/`, historical `specs/`, and generic `.gitignore` entries

- **Decision**: Leave `.specify/scripts/bash/*`, `specs/001-*` through `specs/011-redesign-windows-dnsctl`, and generic `.gitignore` rules (e.g., `Thumbs.db`) untouched.
- **Rationale**: None of these are part of the `dnsctl` application runtime, installer, or user-facing documentation. Modifying `.specify/` could break spec-kit tooling, and historical specs are archival records (with `011-redesign-windows-dnsctl` superseded by this feature).
- **Alternatives considered**:
  - *Delete `specs/011-redesign-windows-dnsctl` or historical specs*: Rejected per spec assumptions; kept untouched unless explicitly requested by the user.
