# Quickstart Validation Guide: Minimal Safe dnsctl

**Feature**: `002-minimal-safe-dnsctl` | **Date**: 2026-11-29

## Prerequisites

- Debian 13 (KDE) workstation (or any Linux environment with Bash 5+, `coreutils`, `util-linux` (`flock`), `libc-bin` (`getent`) for mock-root testing)
- `openresolv` or `NetworkManager` (live host) or mock shims (`tests/test_dnsctl.sh`)
- `shellcheck` for static analysis

## 1. Static Analysis Check

```bash
shellcheck bin/dnsctl install.sh uninstall.sh tests/test_dnsctl.sh
```

Expected: zero warnings or errors (`exit 0`). Also verify `wc -l bin/dnsctl` is within the `~250` line target.

## 2. Automated Mock-Root Test Suite

```bash
bash tests/test_dnsctl.sh
```

Expected: all test cases pass with zero changes to host `/etc` or `/run`, covering:
- Valid/invalid IPv4 and IPv6 addresses and built-in presets (`cloudflare`, `google`, `quad9`)
- `dns-on` fallback to `cloudflare` on missing, empty, unreadable, or malformed config
- `dns-on` / `dns-off` idempotency and non-destruction of unrelated DNS entries
- Exact rollback to previous active servers `A` when switching `A -> B` fails lookup verification across 3 retries, and rollback to `off` when `off -> A` fails
- Concurrency lock contention (`flock`) returning distinct lock-held exit code and `0600` lock file permissions
- Unprivileged `dns-status` non-root execution (4 concise lines)
- Distinct exit codes across error categories and `install.sh` / `uninstall.sh` lifecycle against `DNSCTL_ROOT`

## 3. Live Host Install & Smoke Check (Optional, on Target Debian 13 Host)

```bash
sudo ./install.sh
dns-status
dns-set cloudflare
dns-on
dns-status
dns-off
sudo ./uninstall.sh
```

Expected: `dns-on` enables Cloudflare DNS with manager reported, `dns-status` prints 4 concise lines without root, `dns-off` restores original DNS, and `uninstall.sh` leaves zero installed files.
