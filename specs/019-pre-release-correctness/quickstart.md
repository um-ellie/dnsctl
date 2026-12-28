# Quickstart Validation Guide: Pre-Release Correctness Fixes

**Feature**: `019-pre-release-correctness`
**Date**: 2026-12-29

```bash
bash -n linux/bin/dns linux/tests/test_dns.sh
bash linux/tests/test_dns.sh
```

**Expected**: All 4 new regression tests fail before the fix and pass after; all existing tests pass with 0 failures and zero host DNS changes.
