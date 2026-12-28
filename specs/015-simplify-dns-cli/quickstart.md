# Quickstart Validation Guide: Simplify `dns` Linux CLI

**Feature**: `015-simplify-dns-cli`
**Date**: 2026-12-29

## Prerequisites

- Linux environment with `bash` (standard system Bash 4+) and `curl` (for remote mode).
- Repository checked out at `/home/ellie/Documents/Projects/dnsctl`.

## 1. Run Automated Test Suite

```bash
bash linux/tests/test_dns.sh
```

**Expected outcome**:
- All retained behavior tests pass.
- Legacy-only assertions and sync checks are gone.
- New tests pass covering:
  - Remote uninstall with `dns` installed
  - Remote uninstall with `dns` already deleted
  - Failed download (non-zero exit, nothing executed, system unchanged)
  - Partial/truncated download (non-zero exit, nothing executed, system unchanged)

## 2. Verify Single-Source Structure

```bash
test ! -e linux/lib/shared.sh && test ! -e linux/scripts/sync-shared.sh && echo "Removed OK"
grep -rn "GENERATED:\|LEGACY_\|dnsctl\|dns-on\|dns-off\|dns-set\|dns-status" install uninstall linux/ README.md README.fa.md docs/ || echo "Clean"
```

**Expected outcome**:
- `linux/lib/shared.sh` and `linux/scripts/sync-shared.sh` do not exist.
- Zero legacy or generated sync-marker references remain in executable code, tests, or user documentation (aside from the repository URL slug `um-ellie/dnsctl` itself).

## 3. Verify Tagged Release Default & Override

```bash
grep -n "DNS_BASE_URL" install uninstall README.md README.fa.md docs/linux.md docs/linux.fa.md
```

**Expected outcome**:
- Default URL in `install`, `uninstall`, and docs points to the pinned release tag (`v1.0.0`), not `main`.
- `DNS_BASE_URL` override remains documented and honored.

## 4. Verify Syntax of All Scripts

```bash
bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh
```

**Expected outcome**: Exits `0` with no syntax errors.
