# Quickstart Validation: User-Local Linux Installation

**Feature**: `004-linux-user-local-install` | **Date**: 2026-12-16

1. Run the isolated Linux test suite:
   ```bash
   bash linux/tests/test_dnsctl.sh
   ```
   **Expected**: All tests pass (0 failures), verifying `~/.local/bin` install/uninstall without `sudo` and without touching host files.

2. Test rootless installation into a temporary `HOME`:
   ```bash
   T="$(mktemp -d)" && HOME="$T" bash ./install && ls -la "$T/.local/bin" && rm -rf "$T"
   ```
   **Expected**: `dnsctl` and 4 symlinks (`dns-on`, `dns-off`, `dns-set`, `dns-status`) are created in `$T/.local/bin` with zero `sudo` prompts.
