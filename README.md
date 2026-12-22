**English** | [فارسی](README.fa.md)

# dnsctl

A minimal, zero-dependency CLI to switch system-wide DNS on Linux with automatic lookup verification and exact rollback.

![Platform](https://img.shields.io/badge/platform-Linux-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## Key Features

- **Safe by default**: Verifies DNS resolution through the system resolver after every change and automatically rolls back on failure or signal interruption (`SIGINT`/`SIGTERM`/`SIGHUP`).
- **Zero external dependencies**: Pure Bash using native Linux tools (`openresolv`, `NetworkManager`, or `systemd-resolved`).
- **Exact restoration**: Restores original `openresolv`, `NetworkManager`, or `systemd-resolved` state when disabling custom DNS or rolling back.
- **Custom IPs & presets**: Supports IPv4, IPv6 (including IPv4-mapped IPv6), and built-in presets (`cloudflare`, `google`, `quad9`).
- **Concurrency-safe**: Uses `flock` on `/run/dnsctl.lock` to prevent conflicting changes.

## Requirements

- **Linux only**: Bash 4+, `flock`, `timeout`, `getent`, `sudo` (for non-root changes), and one of `openresolv` (`resolvconf`), `NetworkManager` (`nmcli`), or `systemd-resolved` (`resolvectl`).

## Quick Install

**Remote install**:
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

**From a local clone**:
```bash
./linux/install.sh
```

## Basic Usage

```bash
dnsctl presets       # list built-in presets and their IP addresses
dns-set cloudflare   # save DNS servers (updates active DNS only if already on)
dns-on               # enable saved custom DNS (defaults to cloudflare if unset)
dns-status           # show state, active servers, saved config, manager, and lookup
dns-status --fast    # show status immediately without running a lookup probe
dns-off              # disable custom DNS and restore original system DNS
```

For offline or private networks, pass `--no-verify` to `dns-on` / `dns-set` or set `DNSCTL_TEST_DOMAIN`. Every command also works via `dnsctl <on|off|set|status|presets>` and accepts `-h` / `--help`.

## Uninstall

Restores your original DNS first, then removes installed files:

```bash
./linux/uninstall.sh
```

## Detailed Documentation

Review the full technical breakdown—every file touched, OS setting changed, privilege requirement, reboot persistence, and troubleshooting—before running `dnsctl`:

- [Linux Detailed Guide](docs/linux.md) ([راهنمای کامل لینوکس](docs/linux.fa.md))

## License

Licensed under the [MIT License](LICENSE).
