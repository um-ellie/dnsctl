# Research & Architecture Decisions: Unified `dns` CLI Redesign

**Feature**: `013-dns-cli-redesign`  
**Date**: 2026-12-25  
**Spec**: [spec.md](spec.md)

## 1. Command Surface & File Layout

- **Decision**: Rename the CLI executable from `linux/bin/dnsctl` to `linux/bin/dns` and install only `~/.local/bin/dns` with zero symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`, and `dnsctl` are not installed or dispatched). Keep `linux/bin/dns` as a single Bash 4+ script handling subcommands `on`, `off`, `set`, `status`, `presets`, `uninstall`, and `help`.
- **Rationale**: Matches user decision Q1:A for maximum simplicity and zero command clutter. One executable file with space-separated subcommands is easy to inspect, audit, document, and remove.
- **Alternatives considered**:
  - Keeping `dnsctl` as a symlink alias — rejected by Q1:A because it maintains two names for one command.
  - Keeping `dns-*` symlinks via `basename "$0"` dispatch — rejected by Q1:A because it adds unnecessary symlinks and dispatch complexity.

## 2. Home-Directory-First Storage & Safe Privilege Elevation

- **Decision**: Store persistent user DNS configuration at `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config` (directory mode `0700`, file mode `0600`), eliminating `/etc/dnsctl.conf` completely.
  - When `dns set` runs while custom DNS is inactive, it writes `~/.config/dns/config` directly as the calling user with zero `sudo` prompts.
  - When a mutating command requires root (`dns on`, `dns off`, or `dns set` while custom DNS is active), if invoked via `sudo` (`id -u` is `0` and `SUDO_USER` is non-empty and not `root`), resolve the invoking user's Home directory via `getent passwd "$SUDO_USER"` (validating it is an absolute existing directory) instead of trusting `/root`.
  - When writing `~/.config/dns/config` while elevated, refuse symlinks (`[ -L "$CONFIG_FILE" ]`) and preserve the invoking user's `UID:GID` ownership via `chown`.
  - Keep a single transient lock file (`/run/dns.lock`, mode `0600`) only for serializing concurrent system-wide DNS mutations, and clean it on uninstall.
- **Rationale**: Linux DNS routing is system-wide so changing it requires root, whereas personal DNS preferences belong in each user's Home directory (isolated per user, writable without `sudo`, zero persistent app files in `/etc`). Checking `SUDO_USER` + rejecting symlinks avoids both losing user config under `sudo`'s `HOME` reset and root-symlink overwrite vulnerabilities.
- **Alternatives considered**:
  - Keeping `/etc/dnsctl.conf` — rejected because it violates Home-first storage, shares one config across users, and requires `sudo` for every `dns set`.
  - Using `sudo -E` — rejected because many `sudoers` policies forbid `-E` and preserving arbitrary environment variables across privilege boundaries increases security risk.
  - Passing config path via a hidden CLI flag — rejected as unnecessary complexity when `SUDO_USER` + `getent passwd` handles standard `sudo` safely.

## 3. Private-DNS Default Policy (No Silent Public Fallback)

- **Decision**: Remove the implicit fallback to `cloudflare` (`1.1.1.1 1.0.0.1`) in `dns on`. If `~/.config/dns/config` is missing, unreadable, empty, or contains no valid saved IPs, `dns on` exits with code `5` and instructs the user to run `dns set <ip> [ip...]` first. Keep `cloudflare`, `google`, and `quad9` solely as optional explicit shortcuts under `dns presets` and `dns set <preset>`.
- **Rationale**: Matches user decision Q3:A and protects privacy by ensuring user DNS traffic is never silently sent to a third-party public resolver.
- **Alternatives considered**:
  - Defaulting to `cloudflare` when unset — rejected by Q3:A.
  - Multi-profile storage (`dns save work ...`) — rejected by Q2:A in favor of a single saved personal DNS list.

## 4. Audit of Existing Uninstall Bugs & Self-Contained Remote Uninstall

Audit of current `linux/uninstall.sh` uncovered 5 concrete defects:
1. **No root-level `uninstall` script**: `curl -fsSL .../uninstall | bash` is unsupported.
2. **Silent error suppression (`|| true`)**: Declined `sudo` or failed backend removal still prints `Uninstalled dnsctl and restored default DNS.` and exits `0`.
3. **Broken fallback reversion when `dnsctl` binary is absent**:
   - `NetworkManager`: deletes `99-dnsctl.conf` **without** calling `nmcli general reload conf`.
   - `systemd-resolved`: deletes `/run/dnsctl.resolved.state` **without** calling `resolvectl revert <iface>`.
   - `openresolv`: does **not** run `resolvconf -d dnsctl`.
4. **No cleanup of legacy/temp files**: Leaves atomic temp files (`*.XXXXXX`) and empty app-owned directories behind.
5. **No post-uninstall verification pass**: Never checks that overrides and files are actually gone.

- **Decision**:
  - Add a root-level `uninstall` launcher mirroring `install` (Linux-only check, local delegation to `linux/uninstall.sh`, or `curl -fsSL "$BASE_URL/linux/uninstall.sh"` into `mktemp -d` with cleanup trap).
  - Make `linux/uninstall.sh` **100% self-contained** (zero dependency on `~/.local/bin/dns` being present or functional) so it reverts and reloads/reverts all three DNS managers directly for both new (`dns` / `99-dns.conf` / `dns.resolved.state`) and legacy (`dnsctl` / `99-dnsctl.conf` / `dnsctl.resolved.state`) entries.
  - Implement a dedicated post-uninstall verification pass that checks every managed and legacy path and active backend state; exit `0` only if 100% clean, otherwise list every remaining item with exact manual reversion commands and exit `1`.
  - Support `dns uninstall` inside `linux/bin/dns` (reusing its own backend/file helpers so remote-installed users can uninstall without fetching a script) AND support `--dry-run` on both `dns uninstall` and `uninstall` so users can preview every change before running.
  - Clean empty `$CONFIG_DIR` via `rmdir` only (never `rm -rf` a directory that could contain unrelated user files).
- **Rationale**: Guarantees 100% reversion and honest reporting whether invoked via `dns uninstall`, `./linux/uninstall.sh`, or `curl -fsSL .../uninstall | bash`, even if the installed binary was already deleted or broken.
- **Alternatives considered**:
  - Having `uninstall` download both `linux/uninstall.sh` and `linux/bin/dns` — rejected because duplicating runtime dependencies in the uninstaller is unnecessary and fragile when `linux/uninstall.sh` can be compact and self-contained.
  - Keeping `|| true` on cleanup — rejected because it hides incomplete reversions and leaves DNS silently altered.

## 5. Transparent Output Format & Zero Interactive Pipe Fragility

- **Decision**: Standardize concise, plain-language status lines across `install`, `dns`, and `uninstall`:
  - Prefixed tags: `[OK]`, `[SKIP]`, `[WARN]`, `[FAIL]`, and `[DRY-RUN]` for preview mode.
  - Every mutating step states exact file path(s), DNS manager, previous and new servers, and verification/rollback outcome.
  - Avoid interactive prompts in `install` / `uninstall` so `curl | bash` remains simple, deterministic, and safe (piped stdin is the script itself).
  - Emit a non-blocking hint in `dns set` if the user saves a private/loopback IP (RFC 1918 / loopback / ULA) reminding them about `--no-verify` / `DNS_TEST_DOMAIN` if public lookup checks fail.
- **Rationale**: Gives users full visibility into every change without adding complexity, interactive breakage, or bloated logging frameworks.
- **Alternatives considered**:
  - Interactive `[y/N]` prompts via `/dev/tty` — rejected because they complicate piped execution and automation without improving transparency over clear step-by-step output and `--dry-run`.
  - JSON/structured logging flags — rejected as unnecessary complexity outside the requested scope.

## 6. Environment Variables & Testing Strategy

- **Decision**: Standardize environment variables around `dns`:
  - `DNS_BIN_DIR` (default: `${HOME}/.local/bin`)
  - `DNS_CONFIG_DIR` (default: `${XDG_CONFIG_HOME:-${HOME}/.config}/dns`)
  - `DNS_TEST_DOMAIN` (default: `example.com`)
  - `DNS_BASE_URL` (default: `https://raw.githubusercontent.com/um-ellie/dnsctl/main`)
  - `DNS_ROOT` (default: empty; test-only root prefix for `/etc`, `/run`, `/usr/sbin`, `/sbin`)
  - Replace `linux/tests/test_dnsctl.sh` with `linux/tests/test_dns.sh` using the same isolated mock-root pattern (never touching host files), expanded to cover: single `dns` command surface, no legacy symlinks on install, Home-first config without `sudo` when off, `SUDO_USER` Home preservation & symlink rejection, `dns on` refusal when unset, all 3 backends (`openresolv`, `NetworkManager`, `systemd-resolved`), rollback on apply/lookup/write failure and signals, private-IP hint, `--dry-run`, local & remote `uninstall`, missing-binary fallback reversion (verifying `nmcli general reload conf`, `resolvectl revert`, and `resolvconf -d` actually run!), legacy artifact cleanup, atomic temp leftover sweep, incomplete-cleanup non-zero failure reporting, and spaces in `HOME`/`DNS_CONFIG_DIR`.
- **Rationale**: Preserves the repository's zero-dependency, fast, isolated Bash test suite while guaranteeing complete parity across both `dns uninstall` and `linux/uninstall.sh`.
- **Alternatives considered**:
  - Introducing Bats or external test frameworks — rejected to keep zero dependencies.
  - Testing only via `dns uninstall` — rejected because `linux/uninstall.sh` must stay independently verified for the missing-binary and `curl | bash` scenarios.
