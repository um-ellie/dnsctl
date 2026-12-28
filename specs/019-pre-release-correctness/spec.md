# Feature Specification: Pre-Release Correctness Fixes for `dns` Linux CLI

**Feature Branch**: `019-pre-release-correctness`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "Fix the remaining correctness problems in the 'dns' Linux CLI before its first release."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Strict `dig` Answer & Status Verification (Priority: P1)

When `dig` is available, `dns` considers a server healthy only if it returns a successful DNS status (`NOERROR`) **and** at least one answer record for the test domain. Error replies such as `SERVFAIL` or `REFUSED`, as well as an empty answer section (even with `NOERROR` and exit code `0`), fail the check and trigger rollback.

**Why this priority**: `dig` exits `0` for any well-formed DNS packet reply, including `SERVFAIL`, `REFUSED`, and empty answers. Treating those as healthy hides broken or blocking DNS servers.

**Independent Test**: Run `dns on` with a mock `dig` returning (a) `SERVFAIL` with exit `0`, (b) `REFUSED` with exit `0`, (c) `NOERROR` with empty answer section and exit `0`, and (d) `NOERROR` with at least one answer record. Confirm (a)–(c) fail with exit `8` and roll back, while (d) succeeds.

**Acceptance Scenarios**:

1. **Given** `dig` returns exit `0` with `status: SERVFAIL`, **When** lookup verification runs, **Then** the server fails verification and triggers rollback.
2. **Given** `dig` returns exit `0` with `status: REFUSED`, **When** lookup verification runs, **Then** the server fails verification and triggers rollback.
3. **Given** `dig` returns exit `0` with `status: NOERROR` and zero answer records, **When** lookup verification runs, **Then** the server fails verification and triggers rollback.
4. **Given** `dig` returns exit `0` with `status: NOERROR` and at least one answer record for the test domain, **When** lookup verification runs, **Then** the server passes verification.

---

### User Story 2 - Unified Active-Override Discovery Across All Commands (Priority: P1)

`dns set`, `dns on`, `dns off`, `dns status`, and `dns uninstall` all share one single way of finding active overrides (`list_active_backends`). When an override was left active by a different manager than the currently detected one, `dns set` and `dns on` see it—and after `dns on` or `dns set` completes, at most one DNS manager override is active.

**Why this priority**: Split discovery caused `dns set` to think DNS was `off` while another manager's override remained active, and allowed multiple conflicting overrides to remain active simultaneously.

**Independent Test**: Seed an active override on a lower-priority manager (e.g., `NetworkManager` drop-in or `systemd-resolved` state) while `openresolv` is the top detected manager. Run `dns set <ip>` and `dns on`; confirm the stale other-manager override is detected and removed so at most one override remains active afterward.

**Acceptance Scenarios**:

1. **Given** an active override exists on manager A while manager B is the currently detected manager, **When** the user runs `dns set <ip>`, **Then** `dns set` recognizes DNS is active, removes manager A's override, and applies via manager B (or updates in place if same manager) so at most one override is active.
2. **Given** an active override exists on manager A while manager B is the currently detected manager, **When** the user runs `dns on`, **Then** `dns on` clears manager A's override before/when applying manager B so at most one override is active afterward.
3. **Given** any subset of commands (`set`, `on`, `off`, `status`, `uninstall`), **When** checking for active overrides, **Then** all 5 commands use the same shared `list_active_backends` discovery logic.

---

### User Story 3 - Live `systemd-resolved` Drift Detection (Priority: P1)

In `systemd-resolved` mode, `dns status` reads the **live** DNS servers of the affected link (via `resolvectl dns <iface>`), never substituting saved values from `/run/dns.resolved.state` as if they were live. When live servers differ from the expected servers, `dns status` emits a drift warning showing both expected and actual. When live servers cannot be read, `dns status` explicitly reports that live servers could not be read rather than displaying saved values as live.

**Why this priority**: Falling back to the saved state file made drift detection completely blind in `systemd-resolved` mode and hid real link changes behind stale saved numbers.

**Independent Test**:
- Seed `/run/dns.resolved.state` with `SERVERS=10.77.0.1 10.77.0.2`, `/etc/resolv.conf` with stub `127.0.0.53`, and mock `resolvectl dns <iface>` returning `192.168.1.50`. Confirm `dns status --fast` reports `192.168.1.50` as active and emits a drift warning showing expected `10.77.0.1 10.77.0.2` and actual `192.168.1.50`.
- Mock `resolvectl dns <iface>` failing; confirm `dns status --fast` says live servers could not be read / `unknown` instead of echoing the saved `10.77.0.1 10.77.0.2` as live.

**Acceptance Scenarios**:

1. **Given** `/etc/resolv.conf` lists `127.0.0.53` and `resolvectl dns <iface>` returns servers differing from `/run/dns.resolved.state`, **When** `dns status` runs, **Then** `Servers` shows the live servers and a drift `[WARN]` shows both expected and actual servers.
2. **Given** `resolvectl dns <iface>` fails or returns empty while `/etc/resolv.conf` only lists `127.0.0.53`, **When** `dns status` runs, **Then** `dns status` explicitly reports that live servers could not be read and does **not** display saved values as live.

---

### User Story 4 - Shared Exact Restore Logic for `off` and `uninstall` (Priority: P2)

In `systemd-resolved` mode, `dns uninstall` uses the exact same `resolved_restore_link_state` restore logic as `dns off`, restoring the link's saved prior DNS servers, domains, and default-route settings instead of only running `resolvectl revert`. If exact restoration fails or cannot be guaranteed, both `off` and `uninstall` report it honestly with a manual recovery command.

**Why this priority**: Inconsistent restore behavior between `off` and `uninstall` meant uninstalling silently wiped prior custom/DHCP link settings even when the tool had already snapshotted them.

**Independent Test**: Seed `/run/dns.resolved.state` with `PREV_CAPTURED=1`, `PREV_DNS=192.168.10.1`, `PREV_DOMAINS=home.lan`, `PREV_DEFAULT_ROUTE=no`. Run `dns uninstall`; confirm it restores `PREV_DNS`, `PREV_DOMAINS`, and `PREV_DEFAULT_ROUTE` using the same helper as `dns off`. Also verify `PREV_CAPTURED=0` fails honestly with a manual recovery command.

**Acceptance Scenarios**:

1. **Given** a `systemd-resolved` state file with `PREV_CAPTURED=1` and saved prior DNS/domains/default-route, **When** the user runs `dns uninstall`, **Then** it calls the exact same restore logic as `dns off`, restoring the link's prior settings and removing the state file.
2. **Given** a `systemd-resolved` state file with `PREV_CAPTURED=0` or a failing restore command, **When** the user runs `dns uninstall`, **Then** it reports honestly that exact prior settings could not be guaranteed/restored, prints the manual recovery command, and exits `1`.

---

### Edge Cases

- What happens when `dig` returns `NOERROR` with a `CNAME` chain and an `A` record in the answer section? At least one answer record is present, so it passes.
- What happens when `dig` returns `NXDOMAIN`? Status is not `NOERROR`, so it fails.
- What happens when `dig` returns `NOERROR` with only `AUTHORITY` (SOA) records and zero `ANSWER` records? Fails because the answer section is empty.
- What happens when `dns on` or `dns set` removes a conflicting other-manager override, and removing that other override fails? It fails cleanly with non-zero exit and a manual recovery command instead of silently leaving two overrides active.
- What happens when multiple links exist under `systemd-resolved`? `cmd_status` specifically queries `resolvectl dns "$iface"` for the affected link recorded in `/run/dns.resolved.state` (not unrelated links).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: When `dig` is available, `check_lookup()` MUST accept a server reply ONLY if `dig` exits `0`, the DNS response status is `NOERROR`, and the `ANSWER` section contains at least one record for the queried domain. `SERVFAIL`, `REFUSED`, `NXDOMAIN`, and empty answer sections MUST all fail.
- **FR-002**: `dns set`, `dns on`, `dns off`, `dns status`, and `dns uninstall` MUST all share `list_active_backends()` as the single source of truth for discovering active overrides.
- **FR-003**: After `dns on` or active `dns set` succeeds, at most one DNS manager override MUST be active (any stale override belonging to another manager MUST be removed cleanly; if removal fails, abort with non-zero exit and manual recovery hint).
- **FR-004**: In `systemd-resolved` mode, `dns status` MUST read the live servers of the affected link (`resolvectl dns <iface>`) and MUST NOT substitute saved state values as live servers. When live servers differ from expected override servers, emit a drift warning showing both expected and actual. When live servers cannot be read, explicitly report that instead of displaying saved values as live.
- **FR-005**: `dns off` and `dns uninstall` MUST share `resolved_restore_link_state()` for restoring `systemd-resolved` links from saved `PREV_*` state, including honest reporting and manual recovery commands when exact restoration fails or cannot be guaranteed.
- **FR-006**: One regression test per problem MUST be added in `linux/tests/test_dns.sh`, verified to fail before the fix and pass after it, including `SERVFAIL`, `REFUSED`, and empty answer cases for `dig`.
- **FR-007**: All existing tests MUST pass without touching host DNS settings.
- **FR-008**: Constraints MUST hold: pure Bash, `dig` remains optional, all code and comments in English.

### Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of `SERVFAIL`, `REFUSED`, `NXDOMAIN`, and empty-answer `dig` responses fail verification and trigger rollback; 100% of `NOERROR` responses with ≥1 answer record pass.
- **SC-002**: 100% of `dns on` and `dns set` runs starting from another manager's active override leave at most 1 active override afterward; all 5 commands share `list_active_backends()`.
- **SC-003**: 100% of `systemd-resolved` drift scenarios detect live link server changes and warn with expected vs actual; unreadable live servers are explicitly reported as unreadable (0 silent substitution of saved values).
- **SC-004**: 100% of `systemd-resolved` `uninstall` runs invoke the exact same restore logic as `off` and restore prior link settings (or report failure honestly with manual recovery command).
- **SC-005**: All 4 new regression test groups fail before the fix and pass after; 100% of existing tests pass with 0 host DNS changes.

## Assumptions

- `dig +time="$LOOKUP_TIMEOUT" +tries=1 +nocmd +noall +comments +answer "@${srv}" "$TEST_DOMAIN"` produces standard `status: NOERROR` and `ANSWER: <N>` header comments plus answer lines, making strict pure-Bash parsing reliable without extra tools.
- When `dig` is absent, the existing indirect fallback (`timeout 3 getent hosts` / `resolvectl query`) remains unchanged with its explicit `(indirect)` label.
- Existing exit codes (`0`–`10`) keep their current meanings.
