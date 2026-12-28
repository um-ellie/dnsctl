# Data Model: Architecture Deepening and Consistency Improvements

**Feature**: `014-architecture-deepening`  
**Date**: 2026-12-28

## Entities

### 1. Artifact Inventory (`linux/lib/shared.sh`)

Canonical list of managed, legacy, and temporary artifacts owned or cleaned up by `dnsctl`:

- **Legacy CLI names**: `dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`
- **Current CLI name**: `dns`
- **openresolv interfaces**: `dns` (current), `dnsctl` (legacy)
- **NetworkManager drop-ins**: `99-dns.conf` (current), `99-dnsctl.conf` (legacy), plus atomic temp patterns `99-dns.conf.??????`, `99-dnsctl.conf.??????`
- **systemd-resolved state files**: `/run/dns.resolved.state` (current), `/run/dnsctl.resolved.state` (legacy), plus atomic temp patterns `*.??????`
- **Runtime locks & legacy global config**: `/run/dns.lock`, `/run/dnsctl.lock`, `/etc/dnsctl.conf`, `/etc/dnsctl.conf.??????`
- **User configuration**: `$CONFIG_DIR/config`, `$CONFIG_DIR/config.??????` (parent `$CONFIG_DIR` removed only if empty)

**Validation / invariants**:
- Every entry in `linux/install.sh`'s legacy warning check derives from the same legacy CLI names and legacy global config definitions.
- Every removal step and every post-uninstall verification step in `dns uninstall` and `linux/uninstall.sh` iterates over this exact inventory.

### 2. Invoker Home Context

Resolved identically in `linux/bin/dns` and `linux/uninstall.sh` via canonical `resolve_invoker_home`:

- **Fields**:
  - `INVOKER_HOME`: real invoking user's home directory (from `getent passwd "$SUDO_USER"` when elevated as root with non-root `SUDO_USER`, otherwise `${HOME:-}`)
  - `INVOKER_UID`: numeric UID of `SUDO_USER` (when resolved)
  - `INVOKER_GID`: numeric GID of `SUDO_USER` (when resolved)
  - `BIN_DIR`: `${DNS_BIN_DIR:-${INVOKER_HOME}/.local/bin}`
  - `CONFIG_DIR`: `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-${INVOKER_HOME}/.config}/dns}`
  - `CONFIG_FILE`: `${CONFIG_DIR}/config`
- **Invariants**:
  - Parsed consistently with `IFS=: read -r _ _ uid gid _ home_dir _ <<< "$entry"`.
  - Validated to be an absolute path (`/*`) and an existing directory (`-d`).
  - Handles spaces in paths safely.

### 3. DNS Manager Adapter (`backend_op`)

Unified seam implemented by 3 real adapters (`openresolv`, `NetworkManager`, `systemd-resolved`):

- **Supported operations**:
  - `status`: exit 0 if current override is active
  - `legacy_status`: exit 0 if legacy `dnsctl` override is active
  - `servers`: print active override nameservers (space-separated)
  - `override_path`: print path/identifier of current override
  - `apply <ip...>`: apply new DNS servers
  - `remove`: remove current override and reload/revert manager
  - `remove_legacy`: remove legacy override and reload/revert manager
  - `verify_lookup <domain>`: perform one manager-appropriate lookup check (timeout `1s`)

### 4. Mutation Transaction State

Guard context active only during DNS-mutating operations (`on`, `off`, active `set`):

- **Fields**: `ROLLBACK_ARMED` (`0`/`1`), `PREV_ACTIVE` (`0`/`1`), `PREV_SERVERS` (space-separated string), `TMP_FILE` (current atomic temp file path)
- **State transitions**:
  1. `IDLE` → (`maybe_elevate`, `acquire_lock`, `init_user_paths`) → `LOCKED`
  2. `LOCKED` → (snapshot prior active state, set `ROLLBACK_ARMED=1`) → `MUTATING`
  3. `MUTATING` → (`apply`, `verify_lookup`, optional `write_user_config`) → `COMMITTED` (`ROLLBACK_ARMED=0`)
  4. `MUTATING` → (apply error / lookup error / write error / `INT`/`TERM`/`HUP`) → `ROLLING_BACK` → (`rollback`, `ROLLBACK_ARMED=0`, `cleanup_tmp`) → exit with specific error code (`7`, `8`, `9`, or `10`)
