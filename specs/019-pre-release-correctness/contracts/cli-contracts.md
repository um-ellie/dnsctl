# CLI Contracts: Pre-Release Correctness Fixes

**Feature**: `019-pre-release-correctness`
**Date**: 2026-12-29

- `check_lookup()` with `dig`: fails on `SERVFAIL`, `REFUSED`, `NXDOMAIN`, `ANSWER: 0`, or empty answer section even when `dig` exits `0`. Passes only on `NOERROR` with ≥1 answer record.
- `dns set` / `dns on`: detect active overrides via `list_active_backends()` and clear any stale override belonging to another manager so at most one override is active afterward.
- `dns status`: in `systemd-resolved` mode with stub `/etc/resolv.conf`, reads live servers from `resolvectl dns <iface>`, warns on drift against expected servers, and reports `unreadable` (with `[WARN]`) if live servers cannot be read instead of showing saved values.
- `dns uninstall`: uses the exact same `resolved_restore_link_state()` helper as `dns off`, restoring saved prior link settings (or failing honestly with manual recovery command).
