# Installer Contract: Unified `curl` Entry Point

**Feature**: `003-cross-platform-dnsctl` | **Date**: 2026-12-16

## Entry Point (`/install`)

A single polyglot script at the repository root that detects the operating system and dispatches to the matching platform installer.

### Supported Invocations

- **Linux terminal**:
  ```bash
  curl -fsSL <RAW_BASE_URL>/install | bash
  ```
- **Windows 11 (Git Bash)**:
  ```bash
  curl -fsSL <RAW_BASE_URL>/install | bash
  ```
- **Windows 11 (Command Prompt)**:
  ```cmd
  curl.exe -fsSL <RAW_BASE_URL>/install -o "%TEMP%\dnsctl-install.cmd" && "%TEMP%\dnsctl-install.cmd"
  ```
- **Windows 11 (PowerShell)**:
  ```powershell
  curl.exe -fsSL <RAW_BASE_URL>/install -o "$env:TEMP\dnsctl-install.cmd"; & "$env:TEMP\dnsctl-install.cmd"
  ```

### Dispatch Rules

1. **Linux**: Runs `linux/install.sh` (installs to `/usr/local/bin`, initializes `/etc/dnsctl.conf`).
2. **Windows 11**: Runs `windows/install.ps1` via `powershell.exe -NoProfile -ExecutionPolicy Bypass` (installs to `%LocalAppData%\dnsctl\bin`, adds to User `PATH`, initializes `%ProgramData%\dnsctl\config.json` on first `dns-set`/`dns-on` or during install).
3. **Unsupported OS**: Exits non-zero with `Error: Unsupported OS (<name>). Supported: Linux, Windows 11.`
4. **Uninstallation**:
   - Linux: `sudo /usr/local/bin/...` or `sudo ./linux/uninstall.sh` (runs `dns-off` first, removes binary, symlinks, and `/etc/dnsctl.conf`).
   - Windows 11: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"` (runs `dns-off` first, removes `%LocalAppData%\dnsctl`, removes PATH entry, removes `%ProgramData%\dnsctl`).
