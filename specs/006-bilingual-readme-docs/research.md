# Research & Code Audit: Bilingual Documentation Suite

**Feature**: `006-bilingual-readme-docs` | **Date**: 2026-12-16

## 1. Documentation File Organization

- **Decision**: Place concise landing pages at `README.md` (English) and `README.fa.md` (Persian), and detailed component/system-impact guides in `docs/`:
  - `docs/linux.md` & `docs/linux.fa.md`
  - `docs/windows.md` & `docs/windows.fa.md`
- **Rationale**: Keeps the repository root clean and readable in ~2 minutes while giving Linux and Windows users dedicated, mirrored, deep-dive references with tables and step-by-step behavior.
- **Alternatives Considered**: Placing `README.md` / `README.fa.md` inside `linux/` and `windows/` subdirectories — `docs/` provides a single predictable documentation hub linked from the root README.

## 2. GitHub RTL/LTR Rendering Strategy for Persian (`*.fa.md`)

- **Decision**: Wrap Persian prose sections in `<div dir="rtl"> ... </div>` blocks while keeping all fenced code blocks (```` ```bash ````, ```` ```powershell ````, ```` ```cmd ````) and tables with technical paths/commands cleanly formatted outside or with explicit LTR inline code spans. Put the language switcher (`[English](...) | [فارسی](...)`) at line 1 of every document.
- **Rationale**: GitHub Flavored Markdown defaults to LTR; `<div dir="rtl">` ensures natural right-to-left Persian reading flow while preserving left-to-right alignment for CLI commands and paths.

## 3. Code Audit Findings (Verified Paths, OS Changes & Observations)

### Linux (`install`, `linux/install.sh`, `linux/uninstall.sh`, `linux/bin/dnsctl`)
- **Files Created/Modified**:
  - `~/.local/bin/dnsctl` (or `$DNSCTL_BIN_DIR/dnsctl`, mode `0755`) + symlinks `dns-on`, `dns-off`, `dns-set`, `dns-status`
  - `/etc/dnsctl.conf` (`0644`, `root:root` when run as root)
  - `/run/dnsctl.lock` (`0600`, `flock` lock file)
  - `/etc/NetworkManager/conf.d/99-dnsctl.conf` (`0644`, when NetworkManager backend is used)
  - `/run/resolvconf/interfaces/dnsctl` (via `resolvconf -a dnsctl`, when openresolv backend is used)
  - `/run/dnsctl.resolved.state` (`0644`, when `systemd-resolved` backend is used)
- **Persistence & Reversion**:
  - `/etc/dnsctl.conf` persists across reboots (stores preferred servers only, does not auto-apply on boot).
  - `openresolv` (`/run/resolvconf/interfaces/dnsctl`) and `systemd-resolved` (`/run/dnsctl.resolved.state`, `resolvectl dns`) are runtime/per-session and reset on reboot or `dns-off`.
  - `NetworkManager` drop-in (`/etc/NetworkManager/conf.d/99-dnsctl.conf`) **persists across reboots** until `dns-off` (or manual deletion + `nmcli general reload conf`).
- **Audit Notes to Report (do NOT fix)**:
  - `linux/uninstall.sh` removes `~/.local/bin/*` and `/etc/dnsctl.conf`, but leaves `/run/dnsctl.lock` (cleared on reboot).
  - No `LICENSE` file exists in the repository root.

### Windows (`install`, `windows/install.ps1`, `windows/uninstall.ps1`, `windows/bin/dnsctl.ps1`, `windows/wrappers/dnsctl.cmd`)
- **Files Created/Modified**:
  - `%LocalAppData%\dnsctl\bin\dnsctl.ps1`, `dnsctl.cmd`, `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, `dns-status.cmd`
  - `%LocalAppData%\dnsctl\uninstall.ps1`
  - `%ProgramData%\dnsctl\config.json` and `%ProgramData%\dnsctl\state.json`
  - `%TEMP%\dnsctl-out-*.txt`, `dnsctl-err-*.txt`, `dnsctl-code-*.txt` (temporary during UAC elevation, deleted in `finally`)
  - User `PATH` registry environment variable (`HKCU\Environment\Path`)
  - Adapter DNS settings via `Set-DnsClientServerAddress` (persisted in Windows TCP/IP registry keys `HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip*\Parameters\Interfaces\<GUID>`).
- **Persistence & Reversion**:
  - Adapter DNS changes on Windows **persist across reboots** until `dns-off` (or manual adapter DNS reset).
  - `uninstall.ps1` runs `dnsctl.ps1 off` if `state.json` exists, removes `%LocalAppData%\dnsctl\bin` from User `PATH`, and deletes `%LocalAppData%\dnsctl` and `%ProgramData%\dnsctl`.
- **Audit Notes to Report (do NOT fix)**:
  - `windows/uninstall.ps1` uses `-ErrorAction SilentlyContinue` when removing `%ProgramData%\dnsctl`; if run without elevation when `ProgramData\dnsctl` is ACL-restricted, or if `dnsctl.ps1 off` UAC is cancelled, state/data cleanup may be skipped silently.
