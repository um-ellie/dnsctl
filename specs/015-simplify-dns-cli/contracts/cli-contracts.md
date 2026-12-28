# CLI Contracts: `dns` Install & Uninstall Entry Points

**Feature**: `015-simplify-dns-cli`
**Date**: 2026-12-29

## 1. Root `install` Launcher

- **Usage**:
  - Local clone: `./install`
  - Remote: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0/install | bash`
- **Environment variables**:
  - `DNS_BASE_URL`: Overrides default `https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0`.
  - `DNS_ROOT`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`: Passed through to `linux/install.sh`.
- **Behavior**:
  - Non-Linux OS → stderr error message, exit `1`.
  - Local clone (`linux/install.sh` exists beside launcher) → `exec bash "$SCRIPT_DIR/linux/install.sh" "$@"`.
  - Remote mode → downloads `linux/install.sh` and `linux/bin/dns` into `TMP_DIR`, validates both are non-empty and pass `bash -n`, chmods, runs `bash "$TMP_DIR/install.sh" "$@"`, cleans up `TMP_DIR`.
  - On failed/partial/invalid download → executes nothing, cleans up `TMP_DIR`, leaves system unchanged, exits non-zero.

## 2. `linux/install.sh`

- **Behavior**:
  - Fails with `[FAIL]` and exit `1` if `linux/bin/dns` is missing.
  - Installs only `$BIN_DIR/dns` with mode `0755`.
  - Does **not** create legacy symlinks or print legacy file warnings.
  - Prints `[OK]`, `[INFO]`, and optional `PATH` `[WARN]` lines as before.

## 3. Root `uninstall` Launcher

- **Usage**:
  - Local clone: `./uninstall [--dry-run] [-h|--help]`
  - Remote: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0/uninstall | bash -s -- [--dry-run]`
- **Environment variables**:
  - `DNS_BASE_URL`: Overrides default `https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0`.
  - `DNS_ROOT`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`: Passed through to `dns uninstall`.
- **Behavior**:
  - Non-Linux OS → stderr error message, exit `1`.
  - Local clone (`linux/bin/dns` exists beside launcher) → `exec bash "$SCRIPT_DIR/linux/bin/dns" uninstall "$@"`.
  - Remote mode → downloads `linux/bin/dns` into `TMP_DIR`, validates it is non-empty and passes `bash -n`, chmods, runs `bash "$TMP_DIR/dns" uninstall "$@"`, cleans up `TMP_DIR`. Works identically whether `$BIN_DIR/dns` is installed or already deleted.
  - On failed/partial/invalid download → executes nothing, cleans up `TMP_DIR`, leaves system unchanged, exits non-zero.

## 4. `linux/uninstall.sh`

- **Usage**: `./linux/uninstall.sh [--dry-run] [-h|--help]`
- **Behavior**:
  - Thin delegating wrapper: fails with `[FAIL]` and exit `1` if `$SCRIPT_DIR/bin/dns` is missing; otherwise `exec bash "$SCRIPT_DIR/bin/dns" uninstall "$@"`.
  - Contains zero duplicated uninstall logic.

## 5. `dns uninstall [--dry-run] [-h|--help]` (Canonical Implementation)

- **Behavior** (unchanged for all non-legacy artifacts):
  - Reverts `openresolv` interface `dns` if active.
  - Removes `99-dns.conf` and `99-dns.conf.??????`, reloads NetworkManager if running (or warns if stopped).
  - Reverts `systemd-resolved` interface recorded in `dns.resolved.state`, removes state file and `dns.resolved.state.??????`.
  - Removes `/run/dns.lock`.
  - Removes `$BIN_DIR/dns`.
  - Removes `$CONFIG_FILE` and `$CONFIG_DIR/config.??????`; removes `$CONFIG_DIR` via `rmdir` only if empty.
  - `--dry-run`: prints `[DRY-RUN]` preview, modifies nothing, exits `0`.
  - Verification pass checks all non-legacy targets are absent; exits `0` (`[SKIP]` if nothing to remove, `[OK]` if cleaned) or exits `1` with `[FAIL]` list and manual recovery hints if anything remains.
  - Does **not** touch, warn about, or revert any legacy `dnsctl` / `dns-*` artifacts.

## 6. `dns off` & `dns status`

- `dns off`: operates only on current `dns` backend override; no legacy checks or warnings.
- `dns status [--fast]`: prints the same 6 status lines; no legacy config or override warnings.
