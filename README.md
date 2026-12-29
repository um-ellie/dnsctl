


> **This project has been replaced by [dnsvia](https://github.com/um-ellie/dnsvia),
> a complete rewrite in Go. This repository is archived and no longer maintained.**






<div align="center">

<img src="assets/banner.svg" alt="dnsctl — Personal DNS for Linux, under your control" width="100%">

<br>

[![Platform](https://img.shields.io/badge/platform-Linux-0b1a33?style=flat-square)](docs/linux.md)
[![Version](https://img.shields.io/badge/version-v1.0.2-0e7490?style=flat-square)](docs/linux.md)
[![Dependencies](https://img.shields.io/badge/dependencies-none-059669?style=flat-square)](#requirements)
[![License](https://img.shields.io/badge/license-MIT-334155?style=flat-square)](LICENSE)

**English** · [فارسی](README.fa.md)

</div>

`dnsctl` is a small, transparent command-line tool for switching your personal DNS servers on Linux. Your settings live in your Home directory, nothing persistent is written to `/etc`, and every change is verified — and rolled back automatically if anything goes wrong.

<div align="center">
<img src="assets/demo.gif" alt="dnsctl terminal demo: set, on, status, off" width="820">
</div>

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/install | bash
```

Prefer to read before you run? Download the installer first, inspect it, then execute it:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/install -o install
less install
bash install
```

From a local clone:

```bash
./install
```

## Use

```bash
dns set 1.1.1.1        # save your DNS servers
dns on                 # enable them
dns status             # see what is active right now
dns off                # restore your original DNS
```

That is the whole workflow. A few extras when you need them:

| Command | What it does |
| --- | --- |
| `dns set work cloudflare` | Save a named profile from a preset |
| `dns on work` | Enable a named profile |
| `dns profiles` | List saved profiles |
| `dns presets` | Show built-in presets: `cloudflare`, `google`, `quad9` |
| `dns status --fast` | Status without the lookup probe |
| `dns recover` | Restore the previous state after a crash or `kill -9` |
| `dns uninstall` | Remove everything and verify nothing remains |
| `dns --version` | Print the installed version |

Every subcommand accepts `-h` / `--help`.

## Why dnsctl

- **Home-first.** Your configuration lives in `~/.config/dns/config` (`0600`). No persistent files in `/etc`, no daemons, no shell rc edits.
- **Verified changes.** Before switching, the previous state is journaled. After switching, both the servers and the effective system resolution are checked. Any failure rolls back to exactly what you had.
- **Crash-safe.** If the process is killed mid-change, `dns recover` restores the journaled state. `dns off` always works, even with a corrupt override.
- **Honest status.** `dns status` shows the live servers, the active manager, and warns when something else changed your DNS behind your back.
- **Works with your stack.** NetworkManager, openresolv, and systemd-resolved are all supported and detected automatically.
- **No third-party dependencies.** Pure Bash plus standard Linux tools.

## Requirements

Linux with Bash 4+, `flock`, `timeout`, `getent`, and `sudo` for system-wide DNS changes. `curl` is needed only for remote install and uninstall. One DNS manager must be present: NetworkManager, openresolv, or systemd-resolved.

For private or offline networks where `example.com` does not resolve, pass `--no-verify` to `dns on` / `dns set`, or set `DNS_TEST_DOMAIN` to a domain that does.

## Uninstall

```bash
dns uninstall            # add --dry-run to preview first
```

This reverts any active override, removes the installed command and your saved configuration, and verifies that nothing is left behind. It works even if `~/.local/bin/dns` was already deleted:

```bash
curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.2/uninstall | bash
```

## Security note

The `dns` command is installed in your Home directory (`~/.local/bin/dns`) and re-runs itself with `sudo` to change system DNS. That means any program running as your user could modify it and gain root the next time you run it. **Never grant this script NOPASSWD sudo access.** A small root-owned helper is planned future work; the full trade-off is documented in the [detailed guide](docs/linux.md#security-trade-off).

## Documentation

- [Detailed Linux guide](docs/linux.md) — every file touched, privilege rules, exit codes, and manual recovery
- [راهنمای کامل لینوکس](docs/linux.fa.md) — نسخه فارسی

## License

[MIT](LICENSE)
