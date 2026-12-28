# Quickstart Validation Guide: Fix State Reliability

**Feature**: `016-fix-state-reliability`
**Date**: 2026-12-29

## Prerequisites

- Linux environment with `bash`.
- Isolated mock-root test suite (never touches host DNS settings).

## 1. Run Syntax Check

```bash
bash -n linux/bin/dns linux/tests/test_dns.sh
```

## 2. Run Full Test Suite (Including New Regression Tests)

```bash
bash linux/tests/test_dns.sh
```

**Expected outcome**:
- All existing tests pass.
- New regression tests pass covering:
  1. Cross-manager `dns status` / `dns off` when a higher-priority manager (`openresolv`) is installed while `NetworkManager` or `systemd-resolved` holds an active override, plus non-zero exit with manual recovery command on removal failure.
  2. Allowlisted `sudo` env preservation (`DNS_TEST_DOMAIN`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, `DNS_ROOT` forwarded only when set; unrelated env vars NOT forwarded).
  3. Direct `dig` lookup (dead server fails even if `getent` succeeds; 1 of 2 answering succeeds; timeout is 3s) and indirect fallback note when `dig` is absent.
  4. Honest `on_signal` messages: nothing changed, previous DNS restored, and restore failed with manual recovery command.
