**English** | [فارسی](README.fa.md)

# dnsctl

A minimal, safe command-line tool to switch system-wide DNS on Linux and Windows 11 with automatic lookup verification and exact rollback.

![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20Windows%2011-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## Key Features

- **Safe by default**: Verifies DNS resolution after every change and automatically rolls back to your exact prior DNS on failure or signal interruption (`SIGINT`/`SIGTERM`/`SIGHUP` on Linux).
- **Zero external dependencies**: Uses native Bash (`openresolv`, `NetworkManager`, or `systemd-resolved`) on Linux and built-in PowerShell `DnsClient` cmdlets on Windows 11.
- **Exact restoration**: Restores original `openresolv`/NetworkManager/`systemd-resolved` state on Linux and per-family IPv4/IPv6 DHCP or static settings on Windows 11.
- **Built-in presets & custom IPs**: Supports IPv4, IPv6 (including IPv4-mapped IPv6), and presets (`cloudflare`, `google`, `quad9`).
- **Concurrency-safe**: Uses `flock` on Linux and a global `Mutex` on Windows to prevent overlapping changes.

## Requirements

- **Linux**: Bash, `flock`, `timeout`, `getent`, `sudo` (for non-root mutation), and one of `openresolv` (`resolvconf`), `NetworkManager` (`nmcli`), or `systemd-resolved` (`resolvectl`).
- **Windows 11**: PowerShell 5.1+ with built-in `DnsClient`, `NetAdapter`, and `NetTCPIP` modules, plus Administrator privileges (prompted via UAC when mutating).

## Quick Install

**Linux** (or Git Bash on Windows):
```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash
```

**Windows 11 (Command Prompt)**:
```cmd
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "%TEMP%\dnsctl-install.cmd" && "%TEMP%\dnsctl-install.cmd"
```

**Windows 11 (PowerShell)**:
```powershell
curl.exe -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install -o "$env:TEMP\dnsctl-install.cmd"; & "$env:TEMP\dnsctl-install.cmd"
```

**From a local clone**:
- Linux: `./linux/install.sh`
- Windows 11: `powershell -ExecutionPolicy Bypass -File windows\install.ps1`

## Basic Usage

```bash
dnsctl presets       # view built-in presets and their IP addresses
dns-set cloudflare   # save DNS servers (applies immediately if already active)
dns-on               # enable saved custom DNS (defaults to cloudflare)
dns-status           # show state, active servers, manager, and lookup status
dns-off              # disable custom DNS and restore original system DNS
```

For offline or private networks, set `DNSCTL_TEST_DOMAIN` or pass `--no-verify` to `dns-on` / `dns-set`. Every command also works via `dnsctl <on|off|set|status|presets>` and accepts `-h` / `--help`.

## Uninstall

Restores your original DNS first, then removes installed files:

- **Linux**: `./linux/uninstall.sh`
- **Windows 11**: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"`

## Detailed Documentation

Before running `dnsctl`, review the full technical breakdown of every file touched, OS setting changed, privilege requirement, persistence behavior, and troubleshooting step:

- [Linux Detailed Guide](docs/linux.md) ([راهنمای کامل لینوکس](docs/linux.fa.md))
- [Windows 11 Detailed Guide](docs/windows.md) ([راهنمای کامل ویندوز ۱۱](docs/windows.fa.md))

## License

Licensed under the [MIT License](LICENSE).
