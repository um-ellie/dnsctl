# Quickstart Validation Guide: Cross-Platform `dnsctl`

**Feature**: `003-cross-platform-dnsctl` | **Date**: 2026-12-16

## 1. Linux Validation (Isolated Mock-Root)

1. Run the Linux test suite:
   ```bash
   bash linux/tests/test_dnsctl.sh
   ```
   **Expected**: All 76+ tests pass (`0 failed`), with zero modifications to host `/etc/resolv.conf` or `/etc/dnsctl.conf`.
2. Test OS-detecting `install` script in dry/mock-root mode:
   ```bash
   DNSCTL_ROOT="$(mktemp -d)" bash linux/install.sh
   ```
   **Expected**: Installs `dnsctl` and 4 symlinks into `$DNSCTL_ROOT/usr/local/bin` and `$DNSCTL_ROOT/etc/dnsctl.conf`.

## 2. Windows 11 Validation (Isolated Mock / Live)

1. Run the Windows PowerShell isolated test suite (mocking `NetTCPIP`/`DnsClient` cmdlets):
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File windows\tests\test_dnsctl.ps1
   ```
   **Expected**: Validates IPv4/IPv6 parsing, preset resolution, DHCP-to-static snapshot & restore, static-to-static rollback, and lock contention without touching host adapters.
2. Live smoke test on Windows 11 terminal (CMD or PowerShell):
   ```cmd
   dns-status
   dns-set cloudflare
   dns-on
   dns-status
   dns-off
   dns-status
   ```
   **Expected**: `dns-status` runs without UAC prompt; `dns-on` applies Cloudflare DNS and passes lookup; `dns-off` restores exact prior DHCP/static DNS.
