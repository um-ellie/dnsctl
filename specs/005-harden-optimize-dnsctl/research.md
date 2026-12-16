# Research & Design Decisions: Harden and Optimize dnsctl

**Feature**: `005-harden-optimize-dnsctl` | **Date**: 2026-12-16

## 1. Windows IPv4/IPv6 Independent Restore & Single-Family Isolation

- **Decision**: In `windows/bin/dnsctl.ps1`, restore IPv4 and IPv6 independently using `-AddressFamily` or explicit per-family `netsh`/CIM or `Set-DnsClientServerAddress` calls where `-ResetServerAddresses` is never invoked globally after setting a static family. Specifically:
  - When restoring both families to DHCP, `-ResetServerAddresses` may be used once; when one family is static and the other is DHCP, reset via `netsh interface ip set dns` / `netsh interface ipv6 set dns` or `Set-DnsClientServerAddress` scoped to the specific address family (or reset first, then re-apply the static family!).
  -Wait: "reset first, then re-apply the static family" is even cleaner and uses pure `DnsClient` cmdlets: if either family is DHCP, call `Set-DnsClientServerAddress -InterfaceIndex $idx -ResetServerAddresses` first, then apply whichever family was `static`!
  - When applying custom DNS with only IPv4 (or only IPv6) servers in `Apply-AdapterDns`, explicitly reset the unused family's DNS servers (or set `ResetServerAddresses` before applying the single family) so stale static/DHCP servers on the other family do not leak queries.
- **Rationale**: `Set-DnsClientServerAddress -ResetServerAddresses` in PowerShell's `DnsClient` module resets both IPv4 and IPv6 on the interface. Resetting first and then applying static per-family servers guarantees zero cross-family clobbering.
- **Alternatives Considered**: Direct registry edits under `HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip*\Parameters\Interfaces\*` — rejected because `DnsClient` cmdlets notify the DNS Client service immediately without requiring service restarts.

## 2. Linux `cmd_set` Config/State Atomicity

- **Decision**: In `linux/bin/dnsctl`, capture `PREV_CONF_CONTENT` (if `CONF_FILE` exists) or write/validate `CONF_FILE` atomicity alongside `apply_and_verify`: if `backend_status` is active, run `apply_and_verify` and then `write_atomic "$CONF_FILE"`; if `write_atomic "$CONF_FILE"` fails, invoke `rollback` before exiting with `EXIT_ABORT`.
- **Rationale**: Prevents a split-brain state where the system's active DNS was changed to `B` while `/etc/dnsctl.conf` still contains `A`.
- **Alternatives Considered**: Writing `CONF_FILE` before `apply_and_verify` — rejected because if `apply_and_verify` fails and rolls back, `CONF_FILE` would also need to be rolled back. Rolling back DNS on config-write failure is simpler and preserves `ROLLBACK_ARMED` semantics.

## 3. Direct DNS Verification, Custom Test Domain, `--no-verify`, and Progressive Backoff

- **Decision**:
  - Support `DNSCTL_TEST_DOMAIN` environment variable (defaulting to `example.com`) and `--no-verify` flag on `on` and `set` commands.
  - On Linux, prefer querying the active resolver directly (e.g., `resolvectl query` when using `systemd-resolved`, or `dig +time=2 +tries=1` / `nslookup` against the first configured custom server when available, falling back to `timeout 2 getent hosts "$TEST_DOMAIN"`).
  - Replace the fixed `3 x (timeout 3 + sleep 1)` loop with progressive backoff: 3 attempts with `0.2s` then `0.5s` sleep (and 2s per-attempt timeout), bounding total failure time to under 4 seconds in practice (and ~0.7s when servers immediately refuse).
- **Rationale**: `getent hosts` can be satisfied by `/etc/hosts` or local NSS caches; direct DNS query tools bypass host-file false positives when present, while `getent` fallback preserves zero-dependency portability on minimal Debian systems.
- **Alternatives Considered**: Requiring `bind9-dnsutils` (`dig`) as a hard dependency — rejected to keep `dnsctl` dependency-free on minimal Debian 13 installs.

## 4. Linux `systemd-resolved` (`resolvectl`) Backend Support

- **Decision**: Add `systemd-resolved` as a third backend in `linux/bin/dnsctl`, detected after `openresolv` and `NetworkManager`:
  - Detection: `command -v resolvectl >/dev/null 2>&1` and `resolvectl status >/dev/null 2>&1` (with `systemd-resolved` active, or `DNSCTL_ROOT` mock).
  - Apply/Remove: Use `resolvectl dns <iface> <servers...>` and `resolvectl revert <iface>` on the active default-route interface (detected via `ip route show default` / `ip -6 route show default`), storing the active interface and prior per-link DNS in `/run/dnsctl.resolved.state` for exact rollback.
- **Rationale**: Preserves existing priority (`openresolv` > `NetworkManager` > `systemd-resolved`) so existing Debian 13 KDE setups are unaffected while modern `systemd-resolved` systems work out of the box.
- **Alternatives Considered**: Modifying `/etc/systemd/resolved.conf` directly — rejected because `resolvectl dns` / `resolvectl revert` is atomic per-link and requires no daemon restart.

## 5. In-Invocation Caching & Reduced System Queries

- **Decision**:
  - Linux: Cache `resolvconf -l "$RESOLVCONF_IFACE"` output in a script-level variable `_CACHED_RESOLVCONF_OUT` (invalidated on `backend_apply` / `backend_remove`) and reuse `BACKEND` once detected.
  - Windows: In `Cmd-Status`, call `Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex` once without `-AddressFamily` and split IPv4/IPv6 in memory.
- **Rationale**: Eliminates duplicate `fork/exec` and CIM/WMI calls within a single CLI invocation with zero behavioral change.

## 6. Windows Wrapper Consolidation & Clean Elevation

- **Decision**:
  - Keep `windows/wrappers/dnsctl.cmd` as the single source wrapper template; in `windows/install.ps1`, copy/generate `dns-on.cmd`, `dns-off.cmd`, `dns-set.cmd`, and `dns-status.cmd` (or have `dnsctl.ps1` inspect an invoked alias/arg). Keeping a single `dnsctl.cmd` pattern generated at install time removes 4 redundant files from the repository while keeping `dns-on.cmd` etc. in `$BinDir`.
  - In `Invoke-Elevated` (`windows/bin/dnsctl.ps1`), pass encoded command (`-EncodedCommand`) or separate stdout/stderr temp files (`-RedirectStandardOutput` / `-RedirectStandardError` or separate streams) so stdout and stderr are never merged via `*>`, and exit codes are preserved cleanly.
- **Rationale**: `-EncodedCommand` (UTF-16LE Base64) eliminates all single-quote/special-character escaping bugs when forwarding arguments to an elevated `powershell.exe` process.

## 7. Preset Discovery & IPv4-Mapped IPv6 Validation

- **Decision**:
  - Add `dnsctl presets` subcommand (and include preset names/IPs in `dnsctl --help` / `dns-set --help`).
  - Extend `is_valid_ipv6` in `linux/bin/dnsctl` to accept IPv4-mapped IPv6 addresses (e.g., `::ffff:1.1.1.1`) by checking the trailing dotted-quad with `is_valid_ipv4` and counting it as 2 hextets (32 bits).
- **Rationale**: `System.Net.IPAddress.TryParse` on Windows already accepts `::ffff:1.1.1.1`; updating Linux `is_valid_ipv6` achieves full cross-platform parity.
