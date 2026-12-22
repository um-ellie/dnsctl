# Quickstart Validation Guide: Remove Windows Support (Linux-Only)

**Feature**: `012-remove-windows-support`  
**Contract**: [contracts/installer-contract.md](contracts/installer-contract.md)

Use the steps below after implementation to verify every requirement (`FR-001`–`FR-011`) and success criterion (`SC-001`–`SC-006`).

## Prerequisites

- Linux environment with Bash 4+, standard GNU coreutils, `grep`, and Python 3 (optional for link checking) or shell link check.
- Run commands from the repository root.

## Validation Scenarios

### 1. Confirm Windows files are gone (`SC-001`)

```bash
test ! -e windows && test ! -e docs/windows.md && test ! -e docs/windows.fa.md && echo "PASS: Windows artifacts removed"
```

Expected: prints `PASS: Windows artifacts removed`.

### 2. Confirm zero active Windows or cross-platform references (`SC-002`)

```bash
! grep -rniE "windows|powershell|\.ps1|\.cmd|win32|msys|cygwin|mingw|cross-platform|polyglot|multi-platform|چندسکویی" \
  install linux README.md README.fa.md docs
```

Expected: exits `0` with no matches.

### 3. Confirm `install` is a valid executable Bash script (`FR-003`, `FR-004`)

```bash
head -n 1 install
test -x install && bash -n install && echo "PASS: install syntax & executable"
```

Expected: line 1 is `#!/usr/bin/env bash` and prints `PASS: install syntax & executable`.

### 4. Confirm internal documentation links resolve (`SC-003`, `SC-006`)

Verify every relative Markdown link inside `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` points to an existing file (zero links to `docs/windows.md` or `docs/windows.fa.md`), and visually inspect both pairs for symmetric structure and RTL/LTR integrity.

### 5. Run the full Linux automated test suite (`SC-004`, `SC-005`)

```bash
bash linux/tests/test_dnsctl.sh
```

Expected: all existing Linux tests plus the new `test_root_installer_linux_only` test pass with exit code `0`, confirming:
- Local Linux invocation via root `install` succeeds in an isolated `HOME`.
- Simulated `MINGW64_NT-10.0`, `MSYS_NT-10.0`, `CYGWIN_NT-10.0`, `Darwin`, `FreeBSD`, and `unknown` OS values exit `1`, emit `Error: Unsupported OS (<OS>). Only Linux is supported.` to stderr, perform zero downloads, and write zero files.

### 6. Inspect diff scope

```bash
git status -s && git diff --stat
```

Expected: only `windows/*` and `docs/windows*.md` are deleted; only `install`, `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`, and `linux/tests/test_dnsctl.sh` are modified (plus `specs/012-remove-windows-support/`). No changes under `.specify/`, `linux/bin/`, `linux/install.sh`, `linux/uninstall.sh`, or historical `specs/001-*`–`specs/011-*`.
