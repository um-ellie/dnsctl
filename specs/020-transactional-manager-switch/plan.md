# Implementation Plan: Transactional DNS Manager Switching (`v1.0.1`)

**Branch**: `020-transactional-manager-switch` | **Date**: 2026-12-29 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/020-transactional-manager-switch/spec.md`

## Summary

Move cross-manager override removal inside `run_apply_transaction()` with full snapshotting of prior manager(s) and servers so that apply failure, lookup failure, config write failure, and signal interruption all restore the previous override under its original manager—or explicitly report failure with manual recovery command(s). Bump release version/refs to `v1.0.1` without moving the existing `v1.0.0` tag.

## Technical Context

**Language/Version**: Pure Bash (`#!/usr/bin/env bash`, `set -euo pipefail`, Bash 4+)
**Primary Dependencies**: None added.
**Testing**: Isolated mock-root test suite (`linux/tests/test_dns.sh`).
**Constraints**: Pure Bash, no new dependencies, release as `v1.0.1` without moving `v1.0.0`, all code and comments in English.

## Phase Breakdown (TDD)

1. Add regression tests in `linux/tests/test_dns.sh` for cross-manager switch apply failure, lookup failure, config write failure, signal interruption, and failed restore, and verify they fail before the fix.
2. Implement transactional snapshot/remove/rollback in `linux/bin/dns`.
3. Bump version/default release tag to `v1.0.1` in `linux/bin/dns`, `install`, `uninstall`, docs, and tests.
4. Run full test suite & syntax check.

## Complexity Tracking

No constitution violations.
