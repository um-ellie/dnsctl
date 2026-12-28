# Quickstart Validation Guide: Ephemeral NetworkManager & Reliable `systemd-resolved`

**Feature**: `017-ephemeral-nm-resolved`
**Date**: 2026-12-29

## 1. Automated Mock Validation

```bash
bash -n linux/bin/dns linux/tests/test_dns.sh
bash linux/tests/test_dns.sh
```

**Expected**:
- All existing and new mock tests pass with 0 failures.
- No files written to host `/etc` or `/run`.

## 2. Real-System Manual Checklist

See the **Manual Test Checklist** section added to `docs/linux.md` (and `docs/linux.fa.md`) covering:
- Real `NetworkManager` system: verify override lives under `/run/NetworkManager/conf.d/99-dns.conf`, old tool-managed `/etc/NetworkManager/conf.d/99-dns.conf` is migrated cleanly while unmanaged files stay untouched, `dns status` notes ephemerality, and override disappears after reboot.
- Real `systemd-resolved` system: verify `resolvectl status` shows chosen servers with `~.` and `DefaultRoute: yes`, `dns status` shows real upstream servers (not `127.0.0.53`), and `dns off` restores the link's previous DNS settings (and disappears after reboot).
