# Implementation Plan: User-Local Linux Installation (`~/.local`)

**Branch**: `004-linux-user-local-install` | **Date**: 2026-12-16 | **Spec**: [spec.md](file:///home/ellie/Documents/Projects/dnsctl/specs/004-linux-user-local-install/spec.md)

## Summary

Update the Linux installer (`linux/install.sh`), uninstaller (`linux/uninstall.sh`), isolated test suite (`linux/tests/test_dnsctl.sh`), and documentation (`README.md`) so `dnsctl` and its four symlinks install into the user's `~/.local/bin` directory without root privileges, while preserving runtime `sudo` elevation only for system DNS mutations (`dns-on`, `dns-off`, `dns-set`).

## Technical Context

**Language/Version**: `bash` (4.0+)
**Primary Dependencies**: Existing Linux toolchain (`install`, `ln`, `rm`, `sudo` at runtime only)
**Storage**: `~/.local/bin` for binary & symlinks; `/etc/dnsctl.conf` created on demand by `dns-set`
**Testing**: `bash linux/tests/test_dnsctl.sh` (isolated `HOME` + `DNSCTL_ROOT`)
**Target Platform**: Linux
**Project Type**: CLI installer update
**Constraints**: Zero `sudo` required for `linux/install.sh`; zero regressions in the 76 existing Linux tests.

## Constitution Check

- `.specify/memory/constitution.md` is an unfilled template; no custom gates violated.
- Keeps design minimal, rootless for installation, and preserves full backward compatibility.

## Project Structure

### Documentation (this feature)

```text
specs/004-linux-user-local-install/
├── plan.md
├── research.md
├── quickstart.md
└── tasks.md             # Created by /speckit-tasks
```

### Source Code (files modified)

```text
linux/
├── install.sh           # Install to ~/.local/bin without sudo; check PATH
├── uninstall.sh         # Check dns-status, run dns-off if on, remove ~/.local/bin files
└── tests/
    └── test_dnsctl.sh   # Update install/uninstall tests to use isolated HOME/.local/bin
README.md                # Update Linux install/uninstall paths (no sudo needed for install)
```

## Complexity Tracking

No constitution violations or unnecessary complexity.
