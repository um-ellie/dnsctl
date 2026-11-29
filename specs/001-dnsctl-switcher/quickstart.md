# Quickstart & Validation Guide: dnsctl

**Feature**: `001-dnsctl-switcher` | **Date**: 2026-11-29

## Prerequisites

- Debian 13 (Trixie) workstation (KDE or minimal) with `openresolv` or `NetworkManager` managing DNS.
- Standard system utilities (`bash`, `coreutils`, `getent`, `sudo`, and `nmcli` or `resolvconf`).

## 1. Run Automated Mock Tests (Safe, No System Changes)

Run the standalone test suite against a temporary mock filesystem:

```bash
bash tests/test_dnsctl.sh
```

Expected: All assertions pass (IPv4/IPv6 validation, preset lookup/save/delete, openresolv & NetworkManager backend detection/apply/remove/status, failed lookup automatic rollback, and idempotent `dns-off`).

## 2. Install on Debian 13

```bash
sudo ./install.sh
```

Verifies installation of `/usr/local/bin/dnsctl`, symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`), `/etc/dnsctl.conf`, and `/etc/systemd/system/dnsctl.service` (when systemd is active).

## 3. End-to-End Smoke Scenarios

1. **Check initial status**:
   ```bash
   dns-status
   ```
   Shows `Custom DNS : off`, active DHCP/router DNS, detected manager (`openresolv` or `NetworkManager`), and `Lookup : ok`.

2. **Select preset and enable custom DNS**:
   ```bash
   dns-set cloudflare
   dns-on
   dns-status
   ```
   Verify `Custom DNS : on`, active servers match `1.1.1.1 1.0.0.1`, and `Lookup : ok`.

3. **Verify rollback on broken DNS**:
   ```bash
   dns-set 192.0.2.1
   ```
   Wait <= 2s; verify lookup failure message, automatic rollback to `1.1.1.1 1.0.0.1`, and working `dns-status`.

4. **Restore original DNS**:
   ```bash
   dns-off
   dns-off   # idempotent repeat
   dns-status
   ```
   Verify `Custom DNS : off` and original DHCP/router DNS restored.

5. **Uninstall cleanly**:
   ```bash
   sudo ./uninstall.sh
   ```
   Confirms custom DNS is turned off first if active, all installed binaries, symlinks, service unit, and config files are removed, and `dns-status` command is no longer present.
