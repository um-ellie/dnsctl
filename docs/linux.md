<div align="center">

<img src="../assets/logo.svg" alt="dnsctl logo" width="96">

# dns — Detailed Linux Guide

**English** · [فارسی](linux.fa.md) · [Back to README](../README.md)

</div>

This guide describes exactly what `dns` does on Linux: every file it touches, when it asks for `sudo`, how it recovers from failures, and how to undo everything by hand if you ever need to. It is derived strictly from the shipped code: `install`, `uninstall`, `linux/install.sh`, `linux/uninstall.sh`, and `linux/bin/dns`.

## Contents

- [Components](#components)
- [How it works](#how-it-works)
- [Commands in detail](#commands-in-detail)
- [Environment variables and flags](#environment-variables-and-flags)
- [Files and directories touched](#files-and-directories-touched)
- [Privileges](#privileges)
- [Security trade-off](#security-trade-off)
- [Reboot persistence](#reboot-persistence)
- [Manual reversion](#manual-reversion)
- [Troubleshooting: exit codes](#troubleshooting-exit-codes)
- [v1.0.2 hardening notes](#v102-hardening-notes)

## Components

| Component | Role |
| --- | --- |
| `install` | Installer launcher. Runs the local `linux/install.sh` when present; otherwise downloads `linux/install.sh` and `linux/bin/dns` from the pinned release tag (`v1.0.2`) over HTTPS into a temporary directory, verifies each file before executing anything, then cleans up. |
| `linux/install.sh` | Transactional installer. Installs `~/.local/bin/dns`, Bash completion, and an install manifest; verifies the result and rolls back on failure. Never edits shell rc files or DNS settings. |
| `linux/bin/dns` | The single Bash CLI and the single source of truth for all runtime and uninstall behavior. |
| `uninstall` | Uninstaller launcher. Runs the local `dns uninstall` when present; otherwise downloads `linux/bin/dns` from the pinned tag, verifies it, and runs it. Works even if `~/.local/bin/dns` was already deleted. |
| `linux/uninstall.sh` | Thin local wrapper that delegates to `linux/bin/dns uninstall`. No duplicated logic. |

> [!NOTE]
> Remote downloads are HTTPS-only, time- and size-capped, checked for syntax and expected version, and verified against `SHA256SUMS` when the release provides one. A manifest that is present but missing a needed entry stops the install instead of skipping verification.

## How it works

1. **You save your servers.** `dns set` writes them to `~/.config/dns/config` in your Home directory. Nothing on the system changes yet, and no `sudo` is needed while custom DNS is off.
2. **You switch.** `dns on` detects your DNS manager, records the exact prior state in a write-ahead journal, applies your servers, and verifies that name resolution actually works.
3. **Failures roll back.** If applying or verifying fails — or the process is interrupted by a signal — the previous state is restored and the restoration itself is verified.
4. **Crashes are recoverable.** If the process is killed mid-change, the journal survives in `/run/dnsctl`; `dns recover` restores the recorded prior state.
5. **You switch back.** `dns off` removes every active override across all supported managers and restores the original settings.

### Backend detection order

Managers are checked in strict priority order:

| Priority | Manager | Detected when |
| --- | --- | --- |
| 1 | openresolv | `resolvconf` exists, is not a `resolvectl` shim, and openresolv is installed |
| 2 | NetworkManager | `nmcli` exists and reports `running` |
| 3 | systemd-resolved | `resolvectl` exists and `resolvectl status` succeeds |

### Home-first configuration

- Configuration lives at `${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dns}/config`, directory mode `0700`, file mode `0600`.
- No persistent application files are written to `/etc`.
- Under `sudo`, your Home directory is resolved from the invoking user (`SUDO_USER`), never assumed to be `/root`.
- Symlinked config directories or files are refused rather than followed.

## Commands in detail

### `dns set [--no-verify] <ip|preset> [ip...]`

Saves the default servers, or a named profile with `dns set <name> <ip|preset> [ip...]`.

- Input is validated before any file is touched: a preset (`cloudflare`, `google`, `quad9`) or valid IPv4/IPv6 addresses. Hostnames, malformed addresses, and leading-zero octets such as `01.1.1.1` are rejected.
- While custom DNS is **off**, the config is written atomically with no `sudo` and no system change.
- While custom DNS is **on**, the new servers are applied and verified transactionally; if anything fails, the previous servers come back.
- Private or loopback addresses produce a non-blocking hint about `--no-verify` and `DNS_TEST_DOMAIN`, since public test domains may not resolve on isolated networks.

### `dns on [--no-verify] [profile]`

Enables the saved default servers, or a named profile.

- If nothing is saved yet, it refuses immediately — no `sudo` prompt, and never a silent fallback to a public DNS provider.
- The prior state is journaled before any change, then your servers are applied through the detected manager.
- Verification checks both that at least one configured server answers directly (via `dig`, when available) and that system resolution works. `--no-verify` skips this for private or offline networks.
- On failure or interruption, the exact prior state is restored and the result is reported honestly: nothing changed, previous DNS restored, or rollback failed with a manual recovery command.

### `dns off`

Disables custom DNS and restores the original settings.

- Inspects **all** supported managers, not just the detected one, and removes every active override it owns.
- Idempotent: running it when already off is a clean no-op.
- This is the escape hatch. A managed override whose servers are corrupt or unparseable is still removed, with a clear warning that such an entry cannot be restored on rollback.
- For systemd-resolved, the saved prior link settings (servers, domains, default-route) are restored exactly.

### `dns status [--fast]`

Read-only; no `sudo`, no lock, no changes.

```text
Custom DNS : on
Servers    : 1.1.1.1
Saved      : 1.1.1.1
Config     : /home/you/.config/dns/config
Manager    : systemd-resolved
Lookup     : ok (direct: ok, system: ok)
```

- Shows the live upstream servers, filtering out the systemd-resolved stub addresses (`127.0.0.53`, `127.0.0.54`).
- Warns about **drift** when the live servers match neither your saved default nor any saved profile — including when someone edited the override file directly.
- `--fast` skips the lookup probe for an instant answer.

### `dns profiles`, `dns presets`, `dns completion`, `dns --version`

| Command | Behavior |
| --- | --- |
| `dns profiles` | List named profiles stored alongside the default servers |
| `dns profiles rm <name>` | Remove a profile without touching the rest of the config |
| `dns presets` | List built-in presets: `cloudflare`, `google`, `quad9` |
| `dns completion bash` | Print the Bash completion script (installed user-locally, no rc edits) |
| `dns --version` | Print `dns v1.0.2` |

Profile names must match `^[A-Za-z][A-Za-z0-9_-]*$` and cannot collide with preset names.

### `dns recover`

Restores the prior state recorded in the transaction journal after the process was killed or crashed mid-change. New mutations refuse to run while a journal exists, so a half-finished change is never silently overwritten. If the interrupted operation was `dns off`, recovery brings the prior override back; run `dns off` again to disable it.

### `dns uninstall [--dry-run]`

Every entry point — `dns uninstall`, `./uninstall`, `./linux/uninstall.sh`, and the remote uninstaller — runs the same logic inside `linux/bin/dns`:

1. Reverts active overrides on openresolv, NetworkManager, and systemd-resolved.
2. Removes the installed command, Bash completion, install manifest, and saved configuration.
3. Removes `~/.config/dns` only if it is empty; unrelated files of yours are preserved.
4. Re-checks every path and backend, and exits `0` only when everything is verifiably gone. Anything remaining is listed with the exact manual command to remove it.

`--dry-run` previews every action without changing anything.

## Environment variables and flags

| Name | Default | Purpose |
| --- | --- | --- |
| `DNS_BIN_DIR` | `$HOME/.local/bin` | Install and uninstall directory |
| `DNS_CONFIG_DIR` | `${XDG_CONFIG_HOME:-$HOME/.config}/dns` | Per-user configuration directory |
| `DNS_TEST_DOMAIN` | `example.com` | Domain used for lookup verification |
| `DNS_BASE_URL` | `https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2` | Base URL for remote install/uninstall; must be `https://` |
| `DNS_ROOT` | *(empty)* | Test-harness root prefix; honored only with `DNS_TEST_MODE=1` |
| `--no-verify` | *(off)* | Skip lookup verification on `dns on` and `dns set` |
| `--fast` | *(off)* | Skip the lookup probe in `dns status` |
| `--dry-run` | *(off)* | Preview uninstall actions without changing anything |

## Files and directories touched

| Path | Purpose | When |
| --- | --- | --- |
| `~/.local/bin/dns` | The installed command (`0755`) | Install; removed on uninstall |
| `~/.local/share/bash-completion/completions/dns` | Bash completion | Install; removed on uninstall |
| `~/.local/share/dns/install-manifest` | Records install locations for uninstall | Install; removed on uninstall |
| `~/.config/dns/config` | Your saved servers and profiles (`0600`) | Written by `dns set` |
| `/run/dnsctl/` | Root-owned lock and transaction journal (`0700`) | During mutating commands |
| `/run/NetworkManager/conf.d/99-dnsctl.conf` | Transient NetworkManager override | Only while `dns on` |
| `/run/resolvconf/interfaces/dns-personal` | Transient openresolv entry | Only while `dns on` |
| `/run/dns.resolved.state` | Transient systemd-resolved state, including prior settings | Only while `dns on` |
| `/etc/resolv.conf` | Read for `dns status` | Never written |

Legacy names from older versions (`99-dns.conf`, openresolv interface `dns`) are recognized and migrated only when they carry the tool's managed marker. Unmanaged files are never overwritten or deleted.

## Privileges

| No `sudo` needed | `sudo` required |
| --- | --- |
| Install, `dns set` while off, `dns status`, `dns presets`, `dns profiles`, `dns help`, `--dry-run` previews | `dns on`, `dns off`, `dns set` while on, `dns recover`, uninstall reversion of system overrides |

No systemd units, no cron jobs, no daemons, and no edits to shell startup files — ever.

## Security trade-off

> [!WARNING]
> The `dns` command lives in your Home directory and re-runs itself with `sudo` to change system DNS. Any program running as your user could modify `~/.local/bin/dns` and gain root the next time you invoke it. **Never grant this script NOPASSWD sudo access.**

Mitigations already in place: elevation uses the canonical executable path, path overrides such as `DNS_ROOT` are ignored for privileged operations outside the test harness, config paths are validated inside your Home after symlink resolution, and locks and journals live in a root-owned directory no other local user can interfere with. Splitting out a small root-owned privileged helper remains future work, as do signed release checksums; until then, HTTPS plus the pinned release tag and `SHA256SUMS` are the trust anchor for downloads.

## Reboot persistence

| Survives reboot | Does not survive reboot |
| --- | --- |
| `~/.config/dns/config` — your saved servers and profiles, never auto-applied at boot | All active overrides (NetworkManager drop-in, openresolv entry, systemd-resolved link settings) and the transaction journal in `/run/dnsctl` |

In other words: after a reboot your system is always back on its original DNS, and your saved configuration is waiting for the next `dns on`.

## Manual reversion

If automated reversion cannot run, undo each manager by hand:

```bash
# openresolv
sudo resolvconf -d dns-personal

# NetworkManager
sudo rm -f /run/NetworkManager/conf.d/99-dnsctl.conf
sudo nmcli general reload conf

# systemd-resolved (replace <iface> with your interface, e.g. enp1s0)
sudo resolvectl revert <iface>
sudo rm -f /run/dns.resolved.state
```

## Troubleshooting: exit codes

| Code | Meaning | What to do |
| --- | --- | --- |
| `1` | Invalid command or option, non-Linux system, or incomplete uninstall | Check `dns help`, or follow the manual commands uninstall printed |
| `2` | Root privileges required and `sudo` unavailable | Run as root or install `sudo` |
| `3` | No supported DNS manager found | Make sure NetworkManager is running, or openresolv / systemd-resolved is active |
| `4` | Invalid IP address or unknown preset | Use valid IPv4/IPv6, or a preset from `dns presets` |
| `5` | No personal DNS configured yet | Run `dns set <ip> [ip...]` before `dns on` |
| `6` | Another `dns` command holds the lock | Wait for it to finish; if a journal remains, run `dns recover` |
| `7` | The DNS manager failed to apply or revert | Check `nmcli general`, `resolvectl status`, or `resolvconf` |
| `8` | Lookup verification failed; rolled back | Check connectivity, set `DNS_TEST_DOMAIN`, or use `--no-verify` |
| `9` | Interrupted by signal; rollback ran | Verify with `dns status` |
| `10` | Config or lock I/O failure, or a refused symlink | Check permissions and disk space; ensure `~/.config/dns/config` is not a symlink |

## v1.0.2 hardening notes

- **Privilege boundary.** `DNS_ROOT`, `DNS_BIN_DIR`, and `DNS_COMPLETION_FILE` never reach privileged operations outside explicit `DNS_TEST_MODE=1`. As root, configuration overrides are accepted only inside the invoking user's Home, checked after resolving symlinks and rejecting `..` components.
- **Locking.** Every mutation is serialized by a system lock on the root-owned `/run/dnsctl` directory plus a per-user config lock. No lock file is created or followed, so a planted symlink can never redirect it, and probe children never inherit the lock descriptors — an orphaned `dig` cannot block `dns recover` after a `kill -9`.
- **Journal and recovery.** Prior state is written and fsynced before any mutation, including `dns off`. Unknown prior state aborts `dns on` before changing anything; `dns off` still removes a corrupt managed override and records it as unrestorable, so rollback and recovery report it honestly instead of claiming full restoration.
- **Verification.** Direct server probing and effective system resolution are checked and reported separately. Live servers are never replaced with expected values in `dns status`.
- **Namespaces and ownership.** Managed names are unique (`99-dnsctl.conf`, `dns-personal`); legacy names migrate only when managed. Foreign binaries, completion files, and unmanaged files are never overwritten or deleted.
- **Installer.** Strict arguments, staged and verified installation with rollback, refusal of foreign binaries and downgrades, and an install manifest so uninstall finds custom locations.
- **Downloads.** HTTPS-only, time- and size-capped, syntax- and version-checked, and SHA-256-verified when `SHA256SUMS` or explicit hashes are available. A present manifest missing a needed entry fails closed.
