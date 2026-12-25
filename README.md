**English** | [فارسی](README.fa.md)

# dns

A minimal, transparent, zero-dependency Linux CLI for managing your personal or private DNS servers—storing your config in your Home directory, leaving zero persistent files in `/etc`, verifying every change, and offering a fully verified local and remote uninstaller.

![Platform](https://img.shields.io/badge/platform-Linux-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## Key Features

- **Simple unified command**: One clean `dns` command (`dns set`, `dns on`, `dns off`, `dns status`, `dns presets`, `dns uninstall`, `dns help`) with zero symlink clutter.
- **Home-first & private by default**: Saves your personal DNS servers in `~/.config/dns/config` (`0600`) with zero persistent files in `/etc`, requires no `sudo` to configure while off, and never silently falls back to a third-party public DNS when unset.
- **Safe with exact rollback**: Verifies DNS resolution after every change and automatically rolls back on apply failure, lookup failure, write failure, or signal interruption (`SIGINT`/`SIGTERM`/`SIGHUP`).
- **Full transparency**: Every install, switch, and uninstall prints exact file paths, the DNS manager affected, before/after state, and verification outcomes.
- **Complete, verified uninstall**: Self-contained local and remote (`curl | bash`) uninstall reverts active overrides across `openresolv`, `NetworkManager`, and `systemd-resolved`, cleans legacy artifacts and temp leftovers, supports `--dry-run`, and reports honestly if anything remains.
- **Zero external dependencies**: Pure Bash using native Linux tools.

## Requirements

- **Linux only**: Bash 4+, `flock`, `timeout`, `getent`, `sudo` (for system-wide DNS changes), `curl` (only for remote install/uninstall), and one of `openresolv` (`resolvconf`), `NetworkManager` (`nmcli`), or `systemd-resolved` (`resolvectl`).

## Quick Install

**Remote install**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

**Safer (download and inspect first)**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o install && less install && bash install
```

**From a local clone**:
```bash
./install
```

## Basic Usage

```bash
dns set 10.0.0.2 10.0.0.3   # save your personal DNS servers in ~/.config/dns/config (no sudo when off)
dns on                      # enable your saved personal DNS (refuses until you run dns set)
dns status                  # show state, active servers, saved config, config path, manager, and lookup
dns status --fast           # show status immediately without running a lookup probe
dns off                     # disable custom DNS and restore original system DNS
dns presets                 # list optional built-in presets (cloudflare, google, quad9)
```

For private or offline networks where `example.com` cannot resolve, pass `--no-verify` to `dns on` / `dns set` or set `DNS_TEST_DOMAIN`. Every subcommand accepts `-h` / `--help`.

## Complete Uninstall

Reverts active DNS overrides immediately (even if `~/.local/bin/dns` was already deleted), removes all app files and legacy artifacts, removes `~/.config/dns` only if empty, and verifies that nothing remains.

**Remote uninstall**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash
```

**Preview remote uninstall without making changes**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash -s -- --dry-run
```

**From the installed command or local clone**:
```bash
dns uninstall               # or: dns uninstall --dry-run
./uninstall                 # or: ./uninstall --dry-run
```

## Upgrading from Legacy `dnsctl`

The old `dnsctl` and hyphenated commands (`dns-on`, `dns-off`, `dns-set`, `dns-status`) and global `/etc/dnsctl.conf` have been replaced by `dns` and `~/.config/dns/config`. To clean all legacy files cleanly before switching, run `./uninstall` (or `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash`), then reinstall with `install` and run `dns set <ip>`.

## Detailed Documentation

Review the complete technical breakdown—every file touched, OS setting changed, privilege rule, reboot persistence, exit codes, and manual reversion commands:

- [Linux Detailed Guide](docs/linux.md) ([راهنمای کامل لینوکس](docs/linux.fa.md))

## License

Licensed under the [MIT License](LICENSE).
