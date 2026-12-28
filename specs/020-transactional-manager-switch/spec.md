# Feature Specification: Transactional DNS Manager Switching (`v1.0.1`)

**Feature Branch**: `020-transactional-manager-switch`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "Make switching between DNS managers transactional in the 'dns' Linux CLI."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Transactional Cross-Manager Switch with Exact Rollback (Priority: P1)

A Linux user has an active DNS override under one DNS manager (for example, `NetworkManager` or `systemd-resolved`). They run `dns on` or `dns set <ip>` while a different manager (for example, `openresolv`) is now the target manager. The tool snapshots the previous override(s) before removing them. If applying the new override fails, if the lookup verification fails, if writing the user config fails, or if the command is interrupted by a signal (`INT`/`TERM`/`HUP`), the tool removes any partial override left on the new manager and restores the previous override(s) under their original manager(s).

**Why this priority**: Currently, removing the old override happens outside the rollback transaction, so any failure on the new manager silently destroys the user's previous override while falsely claiming DNS was rolled back.

**Independent Test**: Seed an active override under `NetworkManager` (or `systemd-resolved`) while `openresolv` is the top detected manager. Trigger each failure type during `dns on` or `dns set`:
1. Apply failure on the new manager.
2. Lookup failure on the new manager.
3. Config write failure during active `dns set`.
4. Signal interruption (`SIGTERM`) mid-transaction.
Confirm in every case that the new manager's override is removed and the previous override is restored under its original manager.

**Acceptance Scenarios**:

1. **Given** an active override exists under manager A and manager B is the target manager, **When** applying via manager B fails during `dns on` or `dns set`, **Then** manager B has no leftover override, manager A's previous override is restored with its prior servers, and the error reports that previous DNS was restored under manager A.
2. **Given** an active override exists under manager A and manager B is the target manager, **When** lookup verification fails after applying via manager B, **Then** manager B's override is removed, manager A's previous override is restored, and the error reports rollback to manager A with exit `8`.
3. **Given** an active override exists under manager A and manager B is the target manager, **When** writing `$CONFIG_FILE` fails during active `dns set`, **Then** manager B's override is removed, manager A's previous override is restored, and the error reports rollback to manager A with exit `10`.
4. **Given** an active override exists under manager A and manager B is the target manager, **When** `SIGTERM` arrives while the switch transaction is armed, **Then** manager B's override is removed, manager A's previous override is restored, and the message reports restoration under manager A with exit `9`.

---

### User Story 2 - Honest Failure Reporting & Manual Recovery When Restore Fails (Priority: P1)

If restoring the previous override under its original manager fails (or cannot be completed), the tool says exactly that—never claiming DNS was rolled back—and prints the exact manual recovery command(s) for the affected manager(s).

**Why this priority**: False rollback confirmation hides a broken DNS state from the user.

**Independent Test**: During a cross-manager switch where applying or verifying on the new manager fails, force the restore call on the original manager to fail. Confirm the message explicitly states restoration failed (and does NOT say "previous DNS restored" or "rolled back"), names the affected manager(s), and prints manual recovery command(s).

**Acceptance Scenarios**:

1. **Given** a switch from manager A to manager B fails and restoring manager A also fails, **When** the error is printed (for apply failure, lookup failure, config write failure, or signal interruption), **Then** the output explicitly states restoration failed, does not claim rollback succeeded, names manager A, and prints manual recovery command(s).

---

### User Story 3 - `v1.0.1` Patch Release Without Moving `v1.0.0` (Priority: P2)

The release version is bumped to `v1.0.1` in `linux/bin/dns` (`DNS_VERSION`), the remote launchers (`install`, `uninstall`), and documentation (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`). The existing `v1.0.0` git tag is left untouched.

**Why this priority**: Preserves immutable release tags and ensures users installing remotely or checking `dns --version` get the fixed release.

**Independent Test**: Confirm `dns --version` prints `dns v1.0.1`, default `BASE_URL` in `install` and `uninstall` points to `v1.0.1`, and `v1.0.0` still points to the same commit as before.

**Acceptance Scenarios**:

1. **Given** the patch release is prepared, **When** running `dns --version`, **Then** it outputs `dns v1.0.1`.
2. **Given** the existing `v1.0.0` tag in git, **When** `v1.0.1` is released, **Then** `v1.0.0` is not moved or deleted.

---

### Edge Cases

- What happens when multiple managers had active overrides before `on`/`set`? All prior overrides (manager name and servers) are snapshotted; if the new apply fails, the new manager override is removed and every snapshotted prior override is restored (or reported honestly with recovery commands if any fails).
- What happens when the previous override is under the **same** manager as the target? Rollback restores those previous servers under that same manager (existing behavior preserved).
- What happens when removing the stale old-manager override itself fails before the new apply even starts? The tool aborts immediately without modifying the new manager, reports the failure, and prints the manual recovery command.
- What happens when no previous override existed? Rollback simply removes the new manager's override (existing behavior preserved).
- What happens when `SIGTERM` arrives **before** any override is removed/changed (`ROLLBACK_ARMED=0`)? It still reports `nothing changed`.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Before removing any stale override belonging to another DNS manager during `dns on` or active `dns set`, the tool MUST snapshot each active manager and its configured servers.
- **FR-002**: Clearing stale other-manager overrides and applying the new manager override MUST be wrapped inside the armed rollback transaction (`ROLLBACK_ARMED=1`) so that apply failure, lookup failure, config write failure, and signal interruption all trigger full cross-manager rollback.
- **FR-003**: On rollback after a manager switch fails, the tool MUST remove any override created on the new target manager (when different from the original manager) and restore every snapshotted previous override under its original manager.
- **FR-004**: If restoring any previous override fails (or removing the new partial override fails), the tool MUST explicitly state that restoration failed, MUST NOT claim DNS was rolled back or restored, and MUST print manual recovery command(s) for the affected manager(s).
- **FR-005**: Regression tests in `linux/tests/test_dns.sh` MUST cover all 4 failure types during a cross-manager switch (apply failure, lookup failure, config write failure, signal interruption) plus failed restore reporting.
- **FR-006**: All existing tests MUST continue to pass without touching host DNS settings.
- **FR-007**: Release version MUST be bumped to `v1.0.1` across `linux/bin/dns`, `install`, `uninstall`, and docs without moving or modifying the existing `v1.0.0` git tag.
- **FR-008**: Constraints MUST hold: pure Bash, no new dependencies, all code and comments in English.

### Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of cross-manager switch failure cases (apply failure, lookup failure, config write failure, signal interruption) leave the previous override restored under its original manager with no leftover override on the new manager.
- **SC-002**: 100% of failed-restore cases explicitly state restoration failed and print manual recovery command(s), with 0 false "restored" / "rolled back" messages.
- **SC-003**: 100% of new regression tests and all existing tests pass.
- **SC-004**: `dns --version` outputs `dns v1.0.1`, remote launchers default to `v1.0.1`, and the `v1.0.0` git tag remains completely untouched.

## Assumptions

- Snapshotting prior overrides stores arrays of `(manager, servers)` in memory for the duration of the mutation transaction (`PREV_MGRS`, `PREV_MGR_SERVERS`).
- For `systemd-resolved`, snapshotting the `PREV_*` link settings (in addition to `SERVERS`) ensures restoring a previous `systemd-resolved` override preserves its prior link snapshot too.
- When `rollback()` finishes during a manager switch, it restores the original `BACKEND` variable before returning.
