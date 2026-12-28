# Implementation Plan: Pre-Release Correctness Fixes

**Branch**: `019-pre-release-correctness` | **Date**: 2026-12-29 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/019-pre-release-correctness/spec.md`

## Summary

Fix 4 pre-release correctness bugs in `linux/bin/dns`: strict `dig` reply parsing (`NOERROR` + ≥1 answer record), unified `list_active_backends()` discovery across `set`/`on`/`off`/`status`/`uninstall` (ensuring at most one active override after `on`/`set`), live `systemd-resolved` link reads for drift detection in `cmd_status` (never showing saved values as live), and sharing `resolved_restore_link_state()` between `cmd_off` and `run_uninstall`. Verify each with a TDD regression test in `linux/tests/test_dns.sh`.

## Technical Context

**Language/Version**: Pure Bash (`#!/usr/bin/env bash`, `set -euo pipefail`, Bash 4+)
**Primary Dependencies**: Existing coreutils only (`dig` remains optional).
**Testing**: Isolated mock-root test suite (`linux/tests/test_dns.sh`); never touches host DNS.
**Constraints**: Pure Bash, `dig` stays optional, all code and comments in English.
**Scale/Scope**: 2 files modified (`linux/bin/dns`, `linux/tests/test_dns.sh`).

## Phase Breakdown (TDD)

1. Add 4 regression tests (including `SERVFAIL`, `REFUSED`, empty answer, cross-manager `set`/`on`, live `systemd-resolved` drift + unreadable live servers, and `uninstall` exact link restore) in `linux/tests/test_dns.sh` and verify they fail before the fix.
2. Implement the 4 fixes in `linux/bin/dns`.
3. Update mock `dig` in `setup_env()` to output valid `NOERROR` + answer line, and verify all tests pass with 0 failures.

## Complexity Tracking

No constitution violations; minimal targeted fixes in `linux/bin/dns`.
