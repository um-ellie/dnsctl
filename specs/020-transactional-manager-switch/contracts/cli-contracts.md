# CLI Contracts: Transactional DNS Manager Switching (`v1.0.1`)

**Feature**: `020-transactional-manager-switch`
**Date**: 2026-12-29

- On apply failure (`7`), lookup failure (`8`), config write failure (`10`), or signal interruption (`9`) during a manager switch:
  - Target manager override is removed (or reverted if previously active on target).
  - Previous override(s) removed during the switch are restored under their original manager(s).
  - Success message names the restored manager(s).
  - If restoration fails, output explicitly states restoration failed, never claims rollback succeeded, and prints manual recovery command(s) for each failed manager.
- `dns --version` / `-V` outputs `dns v1.0.1`.
- Default remote URLs in `install` and `uninstall` point to `v1.0.1`; `v1.0.0` tag is untouched.
