# Data Model: Simplify `dns` Linux CLI to Single Source of Truth

**Feature**: `015-simplify-dns-cli`
**Date**: 2026-12-29

This feature is a CLI simplification with no database or network schema. The "entities" are the managed filesystem artifacts and runtime entry points.

## Managed Artifacts (Current / Retained Only)

| Artifact | Path (relative to `$DNS_ROOT` or user env) | Owner | Lifecycle |
|----------|-------------------------------------------|-------|-----------|
| Main executable | `$DNS_BIN_DIR/dns` (default `~/.local/bin/dns`) | `install` / `linux/install.sh` | Installed with mode `0755`; removed by `uninstall` |
| User DNS config | `$DNS_CONFIG_DIR/config` (default `${XDG_CONFIG_HOME:-~/.config}/dns/config`) | `dns set` | Created/updated atomically; removed by `uninstall` (plus `config.??????` temp leftovers) |
| User config directory | `$DNS_CONFIG_DIR` | `dns set` | Removed via `rmdir` during `uninstall` only when empty; preserved otherwise |
| openresolv interface | `dns` (`$ROOT/run/resolvconf/interfaces/dns`) | `dns on` / `dns set` | Reverted via `resolvconf -d dns` on `off` or `uninstall` |
| NetworkManager drop-in | `$ROOT/etc/NetworkManager/conf.d/99-dns.conf` | `dns on` / `dns set` | Written atomically; removed + `nmcli general reload conf` on `off` or `uninstall` (plus `99-dns.conf.??????` temp leftovers) |
| systemd-resolved state | `$ROOT/run/dns.resolved.state` | `dns on` / `dns set` | Records `INTERFACE=<iface>` and `SERVERS=<ips>`; reverted via `resolvectl revert <iface>` and removed on `off` or `uninstall` (plus `dns.resolved.state.??????` temp leftovers) |
| Runtime lock file | `$ROOT/run/dns.lock` | `dns` mutations | Removed by `uninstall` if stale |

## Removed Legacy Artifacts (Out of Scope / Untouched)

The CLI no longer reads, detects, warns about, reverts, or deletes:
- Binaries/symlinks: `dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`
- Config/state/drop-in/lock files: `/etc/dnsctl.conf*`, `/etc/NetworkManager/conf.d/99-dnsctl.conf*`, `/run/dnsctl.resolved.state*`, `/run/dnsctl.lock`
- openresolv interface: `dnsctl`

## Repository Files Changed

| File | Action | Role After Change |
|------|--------|-------------------|
| `linux/bin/dns` | Modify | Single source of truth for all CLI and uninstall logic; legacy removed |
| `linux/install.sh` | Modify | User-local installer for `dns` only; legacy detection/warnings removed |
| `linux/uninstall.sh` | Modify | Thin wrapper delegating to `linux/bin/dns uninstall "$@"` |
| `install` | Modify | Root launcher (local/remote) pinned to `v1.0.0`, `DNS_BASE_URL` override, validated download, clean temp trap |
| `uninstall` | Modify | Root launcher (local/remote) delegating to `linux/bin/dns uninstall "$@"`, pinned to `v1.0.0`, `DNS_BASE_URL` override, validated download, clean temp trap |
| `linux/lib/shared.sh` | Delete | Duplicated shared source removed |
| `linux/scripts/sync-shared.sh` | Delete | Sync script removed |
| `linux/tests/test_dns.sh` | Modify | Remove legacy & sync tests; add remote uninstall (with/without installed `dns`) & failed/partial download tests |
| `README.md` | Modify | Match new architecture, legacy removal, release tag URL, `DNS_BASE_URL` |
| `README.fa.md` | Modify | Persian mirror of `README.md` updates |
| `docs/linux.md` | Modify | Match new Linux behavior and artifact table |
| `docs/linux.fa.md` | Modify | Persian mirror of `docs/linux.md` updates |

## Entry-Point State Flow (Remote Download)

```
Start (remote mode, Linux)
  -> Create TMP_DIR + register EXIT trap (rm -rf TMP_DIR)
  -> Download required file(s) via curl -fsSL from $BASE_URL
       [fail] -> Cleanup TMP_DIR -> Exit non-zero (nothing executed, system unchanged)
  -> Validate each file: exists, non-empty (-s), valid Bash syntax (bash -n)
       [fail] -> Cleanup TMP_DIR -> Exit non-zero (nothing executed, system unchanged)
  -> chmod +x required file(s)
  -> Execute via bash "$TMP_DIR/..." "$@" (NOT exec, so EXIT trap runs)
  -> Cleanup TMP_DIR -> Return child exit code
```
