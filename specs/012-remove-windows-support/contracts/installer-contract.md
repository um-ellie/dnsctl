# Contract: Top-Level Installer (`install`)

**Feature**: `012-remove-windows-support`  
**Path**: `install`  
**Mode**: `0755`, LF line endings, line 1 shebang `#!/usr/bin/env bash`

## Purpose

Single-purpose, Linux-only entry point that delegates installation to `linux/install.sh` (from a local clone) or fetches and executes `linux/install.sh` + `linux/bin/dnsctl` (when piped/run remotely), and refuses all non-Linux operating systems immediately.

## Invocation

```bash
# Remote install (Linux)
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash

# Local clone install (Linux)
./install [args...]
bash install [args...]
```

## Environment Variables

| Variable | Default | Behavior |
| --- | --- | --- |
| `DNSCTL_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/main` | Base URL for remote fetch on Linux only. |
| `DNSCTL_BIN_DIR` | *(forwarded to `linux/install.sh`)* | Target installation directory (`$HOME/.local/bin` by default). |

## OS Dispatch & Exit Codes

OS identifier is obtained via `uname -s 2>/dev/null || echo unknown`.

| Detected OS | Action | Stderr | Exit Code |
| --- | --- | --- | --- |
| `Linux` (local `linux/install.sh` exists relative to `install`) | `exec bash "$SCRIPT_DIR/linux/install.sh" "$@"` | Delegated to `linux/install.sh` | Exit code of `linux/install.sh` (`0` on success) |
| `Linux` (remote / piped, no local `linux/install.sh`) | Creates temp dir (`mktemp -d`, removed via `EXIT` trap), downloads `linux/install.sh` and `linux/bin/dnsctl` via `curl -fsSL` from `$BASE_URL`, marks executable, runs `exec bash "$TMP_DIR/install.sh" "$@"` | Only on download/install error | Exit code of `curl` or `linux/install.sh` (`0` on success) |
| Any other value (`MINGW*`, `MSYS*`, `CYGWIN*`, `Darwin`, `FreeBSD`, `unknown`, etc.) | Performs **no** downloads, **no** temp-file creation, and **no** filesystem changes | `Error: Unsupported OS (<OS_NAME>). Only Linux is supported.` | `1` |

## Negative Constraints (Guaranteed Absent)

- No Windows batch preamble (`: << 'CMDBLOCK'`, `@echo off`, `powershell.exe`, `irm ... | iex`).
- No `MINGW*`, `MSYS*`, or `CYGWIN*` case branch.
- No references to Windows or `windows/install.ps1` anywhere in comments, strings, or code.
