# Data Model: Unified `dns` CLI Redesign

**Feature**: `013-dns-cli-redesign`  
**Date**: 2026-12-25  
**Spec**: [spec.md](spec.md)

## Entities

### 1. User DNS Configuration (`config`)

- **Location**: `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config`
  - Directory mode: `0700`
  - File mode: `0600`
  - Owner: invoking user (`UID:GID`), never `root:root` unless invoked directly as root
  - Symlink safety: refused if target path is a symlink when writing
- **Format**: Simple `KEY="VALUE"` text file (one key):
  ```ini
  # dns configuration (personal DNS servers)
  SERVERS="10.0.0.2 10.0.0.3"
  ```
- **Validation Rules**:
  - `SERVERS` must contain 1 or more valid IPv4 or IPv6 addresses (including IPv4-mapped IPv6 such as `::ffff:1.1.1.1`).
  - Rejects leading-zero IPv4 octets (e.g., `01.1.1.1`), octets > 255, malformed IPv6, and hostnames.
  - Missing, unreadable, empty, or malformed files yield an empty saved server list (`Saved : none`); `dns on` refuses to proceed until valid servers are saved.
- **Lifecycle**:
  - Created/updated atomically (`${CONFIG_FILE}.XXXXXX` → `mv -f`) by `dns set`.
  - Read by `dns on` and `dns status`.
  - Removed (along with any `config.*` temp leftovers and empty parent dir via `rmdir`) by `dns uninstall` / `linux/uninstall.sh`.

### 2. Active DNS Override (Transient OS State)

Exists **only** between `dns on` and `dns off` (or `dns uninstall` / rollback). Zero persistent config files live in `/etc`.

| Backend | Override Artifact | Active Detection | Apply | Revert |
| --- | --- | --- | --- | --- |
| `openresolv` | `${ROOT}/run/resolvconf/interfaces/dns` | `resolvconf -l dns` non-empty or interface file exists | `printf 'nameserver %s\n' "$@" \| resolvconf -m 0 -x -a dns` | `resolvconf -d dns` |
| `NetworkManager` | `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf` (`0644`) | Drop-in file exists | Write `[global-dns-domain-*]\nservers=<csv>\n` atomically + `nmcli general reload conf` | Remove drop-in + `nmcli general reload conf` |
| `systemd-resolved` | `${ROOT}/run/dns.resolved.state` (`0644`) | State file exists | Revert old iface if changed; `resolvectl dns <iface> "$@"`; write `INTERFACE=<iface>\nSERVERS=<list>\n` atomically | `resolvectl revert <iface>` + remove state file |

### 3. Transient Lock (`dns.lock`)

- **Location**: `${ROOT}/run/dns.lock` (mode `0600`)
- **Purpose**: Non-blocking exclusive `flock` preventing concurrent mutating operations (`dns on`, `dns off`, `dns set` while active, `dns uninstall`).
- **Lifecycle**: Opened during mutating operations; removed on `dns uninstall` / `linux/uninstall.sh`.

### 4. Managed Artifact Inventory (for Transparency & Uninstall Verification)

Both `dns uninstall` and `linux/uninstall.sh` operate on and verify the exact same inventory:

| Category | New Paths | Legacy Paths (prior `dnsctl` versions) |
| --- | --- | --- |
| Executables / shortcuts | `$BIN_DIR/dns` | `$BIN_DIR/dnsctl`, `$BIN_DIR/dns-on`, `$BIN_DIR/dns-off`, `$BIN_DIR/dns-set`, `$BIN_DIR/dns-status` |
| User Home config | `$CONFIG_DIR/config`, `$CONFIG_DIR/config.*` (then `rmdir "$CONFIG_DIR"` if empty) | *(none in Home)* |
| Global config | *(none — eliminated)* | `${ROOT}/etc/dnsctl.conf`, `${ROOT}/etc/dnsctl.conf.*` |
| `openresolv` entry | interface `dns` | interface `dnsctl` |
| `NetworkManager` drop-in | `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf`, `99-dns.conf.*` | `${ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf`, `99-dnsctl.conf.*` |
| `systemd-resolved` state | `${ROOT}/run/dns.resolved.state`, `dns.resolved.state.*` | `${ROOT}/run/dnsctl.resolved.state`, `dnsctl.resolved.state.*` |
| Runtime lock | `${ROOT}/run/dns.lock` | `${ROOT}/run/dnsctl.lock` |

### 5. State Transitions

```text
[Unconfigured]
   │  dns set <ip...> (no sudo)
   ▼
[Configured / Off] ◄───────────────────────┐
   │  dns on (sudo + lock + verify)        │  dns off (sudo + lock)
   │  (fails/rolls back if unset or bad)   │  OR uninstall
   ▼                                       │
[Active] ──────────────────────────────────┘
   │  dns set <ip...> (sudo + lock + verify; rollback on failure/signal)
   └──► [Active (updated servers)]

[Any state] ──► uninstall / dns uninstall ──► verify all inventory clean ──► [Clean / Exit 0]
                                          └──► items remain ──► list + manual steps ──► [Exit 1]
```

### 6. Change & Verification Report (Output Convention)

Plain-language stdout/stderr lines emitted consistently across commands:
- `[OK] <action and exact path or manager state>`
- `[SKIP] <already clean / no-op reason>`
- `[WARN] <non-fatal notice, e.g., legacy file present, private IP lookup note, stopped manager>`
- `[FAIL] <what failed, remaining item, and manual recovery command>`
- `[DRY-RUN] <action that would be performed without changing state>`
