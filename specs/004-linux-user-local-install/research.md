# Research & Decisions: User-Local Linux Installation (`~/.local/bin`)

**Feature**: `004-linux-user-local-install` | **Date**: 2026-12-16

## 1. Rootless User-Local Installation Path

- **Decision**: Install `dnsctl` and the 4 symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`) into `${HOME}/.local/bin` (overridable via `DNSCTL_BIN_DIR` or `HOME` in isolated tests), removing the `sudo` requirement from `linux/install.sh`.
- **Rationale**:
  - Matches Windows 11's user-scoped installation (`%LocalAppData%\dnsctl\bin`).
  - Users can run `curl ... | bash` without `sudo` prompts during installation.
  - `linux/bin/dnsctl` already handles missing `/etc/dnsctl.conf` gracefully (defaults to `cloudflare`) and creates `/etc/dnsctl.conf` atomically on the first `dns-set` (which elevates via `sudo` at runtime).
- **Alternatives Considered**:
  - *Moving `/etc/dnsctl.conf` to `~/.config/dnsctl/`*: Rejected to avoid `sudo` `$HOME` resolution edge cases and keep `linux/bin/dnsctl` runtime behavior unchanged.

## 2. `PATH` Verification & Uninstallation

- **Decision**:
  - `linux/install.sh` checks `case ":$PATH:" in *":$BIN_DIR:"*)` and prints a clear one-line export hint (`export PATH="$HOME/.local/bin:$PATH"`) if missing, without mutating user dotfiles unexpectedly.
  - `linux/uninstall.sh` checks `dns-status` first and only invokes `dns-off` when custom DNS is `on`, avoiding unnecessary `sudo` prompts during uninstall when DNS is already `off`.
