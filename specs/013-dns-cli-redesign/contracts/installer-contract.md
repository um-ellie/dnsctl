# Installer & Uninstaller Contract

**Feature**: `013-dns-cli-redesign`  
**Date**: 2026-12-25  
**Files**: `install`, `linux/install.sh`, `uninstall`, `linux/uninstall.sh`

## 1. Root `install` (Local & Remote)

- **Usage**:
  - Remote: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash`
  - Local: `./install`
- **OS Gate**: Runs only when `uname -s` is `Linux`; all other OS values print `Error: Unsupported OS (<os>). Only Linux is supported.` to stderr and exit `1`.
- **Mode Selection**:
  - If `$SCRIPT_DIR/linux/install.sh` exists locally, `exec bash "$SCRIPT_DIR/linux/install.sh" "$@"`.
  - Otherwise downloads `$DNS_BASE_URL/linux/install.sh` and `$DNS_BASE_URL/linux/bin/dns` via `curl -fsSL` into a `mktemp -d` directory cleaned up on `EXIT`, marks executable, and executes `install.sh`.
- **Defaults**: `DNS_BASE_URL` defaults to `https://raw.githubusercontent.com/um-ellie/dnsctl/main`.

## 2. `linux/install.sh`

- **Privileges**: User (never invokes `sudo`).
- **Actions**:
  1. Creates `$DNS_BIN_DIR` (default: `${HOME}/.local/bin`) if missing.
  2. Installs `linux/bin/dns` to `$DNS_BIN_DIR/dns` with mode `0755`.
  3. Does **not** create legacy `dnsctl`, `dns-on`, `dns-off`, `dns-set`, or `dns-status` symlinks.
  4. Does **not** touch `/etc`, `/run`, shell startup files, or active DNS settings.
- **Output (Transparency)**:
  - `[OK] Installed <path>`
  - `[INFO] No shell startup files or system DNS settings were modified.`
  - `[INFO] Personal DNS config will be stored in <resolved $DNS_CONFIG_DIR/config> when you run 'dns set <ip>'.`
  - `[WARN] <dir> is not in your PATH...` (only if missing from `$PATH`).
  - `[WARN] Legacy files detected: ...` (only if old `dnsctl`/`dns-*` binaries or `/etc/dnsctl.conf` exist, suggesting `dns uninstall` or `./uninstall` to clean them cleanly).
  - Concise next-step hint: `dns set <ip> [ip...]` then `dns on`.

## 3. Root `uninstall` (Local & Remote)

- **Usage**:
  - Remote: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash`
  - Remote preview: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash -s -- --dry-run`
  - Local: `./uninstall [--dry-run]`
- **OS Gate**: Same Linux-only gate as `install`; exits `1` on any non-Linux OS without modifying anything.
- **Mode Selection**:
  - If `$SCRIPT_DIR/linux/uninstall.sh` exists locally, `exec bash "$SCRIPT_DIR/linux/uninstall.sh" "$@"`.
  - Otherwise downloads **only** `$DNS_BASE_URL/linux/uninstall.sh` via `curl -fsSL` into a `mktemp -d` directory cleaned up on `EXIT`, marks executable, and executes it with `"$@"`.
- **Self-contained guarantee**: Never depends on `~/.local/bin/dns` being present, executable, or uncorrupted.

## 4. `linux/uninstall.sh`

- **Flags**:
  - `--dry-run`: Print every planned reversion and deletion prefixed with `[DRY-RUN]` without changing any file or DNS setting; exit `0`.
  - `-h` / `--help`: Print usage and exit `0`.
  - Unknown flag: print error to stderr and exit `1`.
- **Path Resolution**:
  - Honors `DNS_ROOT`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, and `SUDO_USER` (if run under `sudo`, resolves invoking user's Home via `getent passwd "$SUDO_USER"` so the caller's `~/.local/bin` and `~/.config/dns` are cleaned).
- **Execution Order (Self-Contained)**:
  1. **`openresolv` reversion**: If `resolvconf` exists (and is not `resolvectl`, with `openresolv` in binary or `${ROOT}/etc/resolvconf.conf`), revert interface `dns` and legacy interface `dnsctl` if active (`resolvconf -d <iface>`).
  2. **`NetworkManager` reversion**: For `99-dns.conf` and legacy `99-dnsctl.conf` (and matching atomic temp leftovers `99-dns.conf.*`, `99-dnsctl.conf.*`) under `${ROOT}/etc/NetworkManager/conf.d/`: remove file(s) and, if at least one drop-in existed, run `nmcli general reload conf` when `nmcli` reports `running` (otherwise emit `[WARN]` that NM is not running so reload was skipped).
  3. **`systemd-resolved` reversion**: For `${ROOT}/run/dns.resolved.state` and legacy `${ROOT}/run/dnsctl.resolved.state`: read `INTERFACE=...`, run `resolvectl revert <iface>`, remove state file and any `*.XXXXXX` temp leftovers. If `INTERFACE` is unreadable or `resolvectl revert` fails, keep item in `REMAINING` with manual command.
  4. **Runtime locks & legacy global config**: Remove `${ROOT}/run/dns.lock`, `${ROOT}/run/dnsctl.lock`, `${ROOT}/etc/dnsctl.conf`, and `${ROOT}/etc/dnsctl.conf.*`.
  5. **User binaries & legacy shortcuts**: Remove `$BIN_DIR/dns`, `$BIN_DIR/dnsctl`, `$BIN_DIR/dns-on`, `$BIN_DIR/dns-off`, `$BIN_DIR/dns-set`, `$BIN_DIR/dns-status`.
  6. **User Home config**: Remove `$CONFIG_DIR/config` and `$CONFIG_DIR/config.*`; then `rmdir "$CONFIG_DIR"` only if empty (preserve if unrelated files exist, printing `[SKIP]`).
- **Elevation Safety**:
  - When a system-level file or backend reversion is needed and current user lacks permission: invoke `sudo` cleanly.
  - **Never** swallow failures silently (`|| true`) for items that actually exist! Record any failed reversion or unremovable file in `REMAINING` with its exact manual recovery command.
- **Post-Uninstall Verification Pass**:
  - Re-checks every managed/legacy file path and active backend state (`openresolv` `dns`/`dnsctl`, `NetworkManager` drop-ins, `systemd-resolved` state files, locks, legacy `/etc/dnsctl.conf`, binaries, config).
  - If `REMAINING` is empty and nothing was skipped due to error:
    - If items were removed: `[OK] Verified: all DNS overrides restored and all dns files removed.` → exit `0`.
    - If nothing existed at all: `[SKIP] Nothing to remove; system is already clean.` → exit `0`.
  - If `REMAINING` is non-empty:
    - Prints `[FAIL]` listing every remaining item and exact manual command(s) to finish restoration.
    - Exits `1`.
