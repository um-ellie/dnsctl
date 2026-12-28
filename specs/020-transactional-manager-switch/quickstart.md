# Quickstart Validation Guide: Transactional Manager Switching (`v1.0.1`)

**Feature**: `020-transactional-manager-switch`
**Date**: 2026-12-29

```bash
bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh
bash linux/tests/test_dns.sh
git tag --list
```

**Expected**:
- All new regression tests (apply failure, lookup failure, config write failure, signal interruption, failed restore) and all existing tests pass with 0 failures.
- `dns --version` outputs `dns v1.0.1`.
- `v1.0.0` tag remains untouched at its original commit.
