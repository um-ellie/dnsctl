**English** | [فارسی](README.fa.md)

# dnsctl

A minimal, zero-dependency CLI to switch system-wide DNS on Linux and Windows 11 with automatic lookup verification and exact rollback.

![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20Windows%2011-blue) ![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen) ![License](https://img.shields.io/badge/license-MIT-green)

## Key Features

- **Safe by default**: Verifies DNS resolution through the system resolver after every change and automatically rolls back on failure or signal interruption (`SIGINT`/`SIGTERM`/`SIGHUP` on Linux).
- **Zero external dependencies**: Pure Bash (`openresolv`, `NetworkManager`, or `systemd-resolved`) on Linux and built-in PowerShell `DnsClient` cmdlets on Windows 11.
- **Exact restoration**: Restores original `openresolv`, `NetworkManager`, or `systemd-resolved` state on Linux and per-family IPv4/IPv6 DHCP or static settings on Windows 11.
- **Custom IPs & presets**: Supports IPv4, IPv6 (including IPv4-mapped IPv6), and built-in presets (`cloudflare`, `google`, `quad9`).
- **Concurrency-safe**: Uses `flock` on Linux and `Global\dnsctl.lock` Mutex on Windows.

## Requirements

- **Linux**: Bash 4+, `flock`, `timeout`, `getent`, `sudo` (for non-root changes), and one of `openresolv` (`resolvconf`), `NetworkManager` (`nmcli`), or `systemd-resolved` (`resolvectl`).
- **Windows 11**: PowerShell 5.1+ with built-in `DnsClient`, `NetAdapter`, and `NetTCPIP` modules, plus Administrator privileges (prompted via UAC when modifying DNS).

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

- **Linux**: `./linux/uninstall.sh`
- **Windows 11**: `powershell -ExecutionPolicy Bypass -File "%LocalAppData%\dnsctl\uninstall.ps1"`

## Detailed Documentation

Review the full technical breakdown—every file touched, OS setting changed, privilege requirement, reboot persistence, and troubleshooting—before running `dnsctl`:

- [Linux Detailed Guide](docs/linux.md) ([راهنمای کامل لینوکس](docs/linux.fa.md))
- [Windows 11 Detailed Guide](docs/windows.md) ([راهنمای کامل ویندوز ۱۱](docs/windows.fa.md))

## License

Licensed under the [MIT License](LICENSE).
