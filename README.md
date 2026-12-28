**English** | [فارسی](README.fa.md)

# dns

A minimal, transparent, zero-dependency Linux CLI for managing your personal or private DNS servers—storing your config in your Home directory, leaving zero persistent files in `/etc`, verifying every change, and offering a fully verified local and remote uninstaller.

![Platform](https://img.shields.io/badge/platform-Linux-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## Key Features

- **Simple unified command**: One clean `dns` command (`dns set`, `dns on`, `dns off`, `dns status`, `dns presets`, `dns profiles`, `dns completion`, `dns uninstall`, `dns --version`, `dns help`) with zero symlink clutter.
- **Named profiles & drift warnings**: Save multiple DNS profiles (`dns set work 10.0.0.2`, `dns on work`, `dns profiles`, `dns profiles rm work`), detect silent DNS drift in `dns status`, and get user-local Bash tab completion with zero shell rc edits.
- **Home-first & private by default**: Saves your personal DNS servers in `~/.config/dns/config` (`0600`) with zero persistent files in `/etc`, requires no `sudo` to configure while off, and never silently falls back to a third-party public DNS when unset.
- **Safe with exact rollback**: Verifies DNS resolution after every change and automatically rolls back on apply failure, lookup failure, write failure, or signal interruption (`SIGINT`/`SIGTERM`/`SIGHUP`).
- **Full transparency**: Every install, switch, and uninstall prints exact file paths, the DNS manager affected, before/after state, and verification outcomes.
- **Single-source, verified uninstall**: The `dns` executable is the single source of truth for uninstall across `dns uninstall`, `./uninstall`, `./linux/uninstall.sh`, and remote (`curl | bash`) uninstall—even if `~/.local/bin/dns` has already been deleted. Supports `--dry-run`, cleans temp leftovers, and reports honestly if anything remains.
- **Pinned release downloads**: Remote install and uninstall download from a tagged release (`v1.0.1`) by default (overridable via `DNS_BASE_URL`), validate every downloaded file before running it, and leave the system unchanged on failed or partial downloads.
- **Zero external dependencies**: Pure Bash using native Linux tools.

## Requirements

- **Linux only**: Bash 4+, `flock`, `timeout`, `getent`, `sudo` (for system-wide DNS changes), `curl` (only for remote install/uninstall), and one of `openresolv` (`resolvconf`), `NetworkManager` (`nmcli`), or `systemd-resolved` (`resolvectl`).

## Quick Install

**Remote install** (pinned to release `v1.0.1`):
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.1/install | bash
```

**Safer (download and inspect first)**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.1/install -o install && less install && bash install
```

**From a local clone**:
```bash
./install
```

## Basic Usage

```bash
dns set 10.0.0.2 10.0.0.3   # save default DNS servers in ~/.config/dns/config (no sudo when off)
dns set work cloudflare     # save a named profile
dns on                      # enable default DNS (refuses until you run dns set)
dns on work                 # enable a named profile
dns profiles                # list saved profiles (remove with: dns profiles rm work)
dns status                  # show state, servers, config, manager, lookup, and drift warnings
dns status --fast           # show status immediately without running a lookup probe
dns off                     # disable custom DNS and restore original system DNS
dns presets                 # list optional built-in presets (cloudflare, google, quad9)
dns --version               # print installed version (v1.0.1)
```

For private or offline networks where `example.com` cannot resolve, pass `--no-verify` to `dns on` / `dns set` or set `DNS_TEST_DOMAIN`. Every subcommand accepts `-h` / `--help`.

## Complete Uninstall

Reverts active DNS overrides immediately (even if `~/.local/bin/dns` was already deleted), removes all `dns` files and temp leftovers, removes `~/.config/dns` only if empty, and verifies that nothing remains.

**Remote uninstall** (pinned to release `v1.0.1`):
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.1/uninstall | bash
```

**Preview remote uninstall without making changes**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.1/uninstall | bash -s -- --dry-run
```

**From the installed command or local clone**:
```bash
dns uninstall               # or: dns uninstall --dry-run
./uninstall                 # or: ./uninstall --dry-run
./linux/uninstall.sh        # or: ./linux/uninstall.sh --dry-run
```

## Security Note

The `dns` executable is installed in your Home directory (`~/.local/bin/dns`) and re-runs itself with `sudo` for system DNS changes. **Trade-off**: any program running as your user can modify files in your Home directory, including `~/.local/bin/dns`, which would then run with `sudo` privileges the next time you invoke it.

## Detailed Documentation

Review the complete technical breakdown—every file touched, OS setting changed, privilege rule, reboot persistence, exit codes, and manual reversion commands:

- [Linux Detailed Guide](docs/linux.md) ([راهنمای کامل لینوکس](docs/linux.fa.md))

## License

Licensed under the [MIT License](LICENSE).
