---

description: "Actionable, dependency-ordered task list for Unified dns CLI Redesign, Home-First Storage & Verifiable Uninstall"
---

# Tasks: Unified `dns` CLI Redesign, Home-First Storage & Verifiable Uninstall

**Input**: Design documents from `specs/013-dns-cli-redesign/`  
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/cli-contract.md`, `contracts/installer-contract.md`, `quickstart.md`

**Organization**: Tasks are grouped by user story (`US1`–`US5`) so each story can be implemented and validated cleanly and incrementally.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story mapping (`[US1]`, `[US2]`, `[US3]`, `[US4]`, `[US5]`)
- Every task includes exact repository file paths

## Path Conventions

- Repository root: `install`, `uninstall`, `README.md`, `README.fa.md`
- Linux runtime & installers: `linux/bin/dns`, `linux/install.sh`, `linux/uninstall.sh`
- Linux tests: `linux/tests/test_dns.sh`
- Detailed docs: `docs/linux.md`, `docs/linux.fa.md`

---

## Phase 1: Setup (Shared Preparation)

**Purpose**: Establish the new script entry points and clean up legacy script placeholders per `plan.md`.

- [X] T001 Create new executable Bash script scaffold `linux/bin/dns` (`0755`) derived from `linux/bin/dnsctl`, stripping `basename "$0"` symlink dispatch and switching constants from `dnsctl` to `dns` (`/run/dns.lock`, `99-dns.conf`, `/run/dns.resolved.state`, `resolvconf` iface `dns`, `DNS_*` env vars) per `data-model.md` (`Active DNS Override`, `Transient Lock.Location`)
- [X] T002 [P] Create root-level executable launcher `uninstall` (`0755`) mirroring `install` with Linux-only `uname -s` gate, local delegation to `linux/uninstall.sh`, and remote `curl -fsSL "$DNS_BASE_URL/linux/uninstall.sh"` download into `mktemp -d` with `EXIT` cleanup trap per `contracts/installer-contract.md`
- [X] T003 [P] Create isolated mock-root test suite scaffold `linux/tests/test_dns.sh` (`0755`) modeled on `linux/tests/test_dnsctl.sh` using `DNS_ROOT`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`, and `DNS_TEST_DOMAIN` with mocks for `id`, `resolvconf`, `nmcli`, `resolvectl`, `ip`, `getent`, `curl`, `uname`, and `sleep`

---

## Phase 2: Foundational (Core Home-First & Privilege Helpers)

**Purpose**: Shared Home-directory config resolution, safe privilege handling, IP validation, and output formatting required across user stories.

**⚠️ CRITICAL**: Complete before finalizing US1–US4 behavior in `linux/bin/dns`.

- [X] T004 Implement invoking-user Home path resolution (`SUDO_USER` + `getent passwd` validation), `DNS_CONFIG_DIR`/`XDG_CONFIG_HOME` fallback, and symlink-refusing atomic writer (`0700` dir, `0600` file, preserving caller `UID:GID` when elevated) in `linux/bin/dns` for `data-model.md` (`User DNS Configuration.Location`, `User DNS Configuration.SERVERS`)
- [X] T005 Implement standardized `[OK]` / `[SKIP]` / `[WARN]` / `[FAIL]` / `[DRY-RUN]` output helpers and distinct exit codes (`0`–`10`) in `linux/bin/dns` per `data-model.md` (`Change & Verification Report`) and `contracts/cli-contract.md`
- [X] T006 Update `linux/bin/dns` backend helpers (`openresolv`, `NetworkManager`, `systemd-resolved`) to manage `dns` overrides and detect/remove legacy `dnsctl` overrides during `off`/uninstall, plus keep transient lock at `${ROOT}/run/dns.lock` (`0600`) per `data-model.md` (`Active DNS Override`, `Transient Lock.Location`)

**Checkpoint**: Foundational helpers ready — user stories can now be implemented cleanly.

---

## Phase 3: User Story 1 - Unified Space-Separated `dns` Commands (Priority: P1) 🎯 MVP

**Goal**: Deliver the single `dns` command with `on`, `off`, `set`, `status`, `presets`, `uninstall`, and `help` subcommands, removing all legacy `dnsctl`/`dns-*` aliases and enforcing private-DNS-first refusal when `dns on` has no saved servers.

**Independent Test**: Install via `./install` / `linux/install.sh` into a temporary `DNS_BIN_DIR`, verify only `dns` exists (zero legacy aliases), verify `dns help`, `dns presets`, `dns set`, `dns on` (refusing with exit `5` when unset), `dns status`, and `dns off` per `contracts/cli-contract.md`.

### Implementation for User Story 1

- [X] T007 [US1] Implement strict subcommand-only dispatch (`on`, `off`, `set`, `status`, `presets`, `uninstall`, `help`, `-h`/`--help`) and concise personal-DNS-focused help text in `linux/bin/dns` per `contracts/cli-contract.md`
- [X] T008 [US1] Update `cmd_on` in `linux/bin/dns` to refuse with exit `5` and instruct the user to run `dns set <ip>` when `User DNS Configuration.SERVERS` (`data-model.md`) is empty/unset — removing any silent fallback to `cloudflare`
- [X] T009 [US1] Update `cmd_set`, `cmd_off`, `cmd_status`, and `cmd_presets` in `linux/bin/dns` to validate `User DNS Configuration.SERVERS` (`data-model.md`), avoid `sudo` when saving while inactive, emit legacy notices if `/etc/dnsctl.conf` or legacy `dnsctl` override exists, and show the `Config` path line in `dns status` per `contracts/cli-contract.md`
- [X] T010 [P] [US1] Update root `install` script to use `DNS_BASE_URL` and fetch `linux/install.sh` and `linux/bin/dns` (instead of `linux/bin/dnsctl`) with Linux-only enforcement and `mktemp -d` cleanup trap per `contracts/installer-contract.md`
- [X] T011 [P] [US1] Update `linux/install.sh` to install only `$DNS_BIN_DIR/dns` (`0755`) with zero legacy symlinks (`dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`), print the exact config path (`$DNS_CONFIG_DIR/config`), confirm zero shell rc or system DNS edits, warn if `$DNS_BIN_DIR` is missing from `$PATH`, and warn if legacy files are detected per `contracts/installer-contract.md`

**Checkpoint**: User Story 1 delivers a complete, usable MVP `dns` CLI with clean installation.

---

## Phase 4: User Story 2 - Complete, Verifiable Local & Remote Uninstall (Priority: P1)

**Goal**: Provide a 100% self-contained local and remote (`curl | bash`) uninstaller that reverts and reloads/reverts all supported DNS managers (new + legacy), cleans all managed/legacy/temp files and empty Home dirs, supports `--dry-run`, never silently swallows failures, and verifies complete cleanliness afterward.

**Independent Test**: Run `linux/uninstall.sh`, root `uninstall` (local and mock-`curl` remote), and `dns uninstall` with active overrides across all 3 backends (including with `$BIN_DIR/dns` deleted beforehand, legacy files present, leftover `*.XXXXXX` files, and denied elevation), verifying actual manager reload/revert calls, `[DRY-RUN]` no-op behavior, and non-zero failure reporting when anything remains.

### Implementation for User Story 2

- [X] T012 [US2] Rewrite `linux/uninstall.sh` as a 100% self-contained uninstaller supporting `--dry-run` and `-h`/`--help`, resolving `DNS_ROOT`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`, `XDG_CONFIG_HOME`, and `SUDO_USER` Home, reverting and reloading/reverting `openresolv` (`dns`/`dnsctl`), `NetworkManager` (`99-dns.conf`/`99-dnsctl.conf` + `nmcli general reload conf`), and `systemd-resolved` (`dns.resolved.state`/`dnsctl.resolved.state` + `resolvectl revert`), sweeping all `data-model.md` (`Managed Artifact Inventory`) files and atomic temp leftovers, removing empty `$CONFIG_DIR` via `rmdir`, recording failures without silent `|| true`, and running a post-uninstall verification pass that exits `1` with manual recovery commands if anything remains per `contracts/installer-contract.md`
- [X] T013 [US2] Implement `cmd_uninstall` (with `--dry-run` and `-h`/`--help`) in `linux/bin/dns` executing the exact same `data-model.md` (`Managed Artifact Inventory`) reversion, legacy/temp cleanup, empty-dir `rmdir`, honest failure tracking, and post-uninstall verification contract as `linux/uninstall.sh` (including removing `$BIN_DIR/dns` itself) per `contracts/cli-contract.md` and `contracts/installer-contract.md`

**Checkpoint**: Local uninstall, `dns uninstall`, and remote `uninstall` (`curl | bash`) all pass identical reversion and verification guarantees.

---

## Phase 5: User Story 3 - Home-Directory-First Storage & Minimal OS Footprint (Priority: P1)

**Goal**: Confirm zero persistent app config files are created in `/etc`, personal configs stay isolated per user in Home without `sudo` when off, and elevated `dns on` / `dns set` safely resolves the invoking user's Home config and blocks symlink attacks.

**Independent Test**: Run `dns` across two separate temp `HOME` directories and simulated `SUDO_USER` elevation; verify isolated configs (`0600` in `0700` dir), symlink rejection (`EXIT_ABORT` = `10`), and zero files created under `${DNS_ROOT}/etc` except the transient `99-dns.conf` drop-in when `NetworkManager` is active.

### Implementation for User Story 3

- [X] T014 [US3] Audit and finalize `linux/bin/dns` so zero code paths ever create or write `${ROOT}/etc/dnsctl.conf` or any persistent file in `${ROOT}/etc`, and verify `SUDO_USER` Home resolution, `0700`/`0600` permissions, caller `UID:GID` preservation, and symlink refusal on every write to `User DNS Configuration.Location` (`data-model.md`)
- [X] T015 [US3] Add Home-isolation, zero-persistent-`/etc`, no-`sudo` save when off, `SUDO_USER` elevation preservation, symlink-refusal, and spaces-in-`HOME` test cases to `linux/tests/test_dns.sh`

**Checkpoint**: Home-first storage and minimal OS footprint verified across multi-user and elevated scenarios.

---

## Phase 6: User Story 4 - Full Transparency & Plain-Language Change Reporting (Priority: P2)

**Goal**: Every install, set, on, off, status, rollback, and uninstall output clearly states exact file paths touched, DNS manager changed, before/after servers, and honest verification/rollback outcome.

**Independent Test**: Inspect output captured in `linux/tests/test_dns.sh` for `install.sh`, `dns set`, `dns on` (success, apply failure, lookup failure, write failure, signal interrupt), `dns off`, `dns status`, and `uninstall` (`--dry-run`, full clean, partial failure).

### Implementation for User Story 4

- [X] T016 [US4] Ensure `cmd_set`, `cmd_on`, `cmd_off`, `apply_and_verify`, `rollback`, and `on_signal` in `linux/bin/dns` emit explicit `[OK]`/`[SKIP]`/`[WARN]`/`[FAIL]` messages naming exact file paths touched, DNS manager, previous and new servers, rollback trigger/outcome, and verification result (`ok`/`skipped`/`failed`) per `contracts/cli-contract.md`
- [X] T017 [US4] Add transparency output, exact rollback (apply/lookup/write/signal), and honest partial-uninstall reporting assertions to `linux/tests/test_dns.sh`

**Checkpoint**: Every lifecycle action transparently reports exact state and file changes.

---

## Phase 7: User Story 5 - Simple, Safe Private-DNS Workflow & Updated Bilingual Docs (Priority: P3)

**Goal**: Keep private/offline DNS usage smooth (private-IP advisory hint, `--no-verify`, `DNS_TEST_DOMAIN`, IP validation, concurrency lock) and bring all English and Persian docs fully up to date with `dns <subcommand>`, Home config, remote/local uninstall, and legacy migration notes.

**Independent Test**: Run full `linux/tests/test_dns.sh` suite including private-IP hint, invalid IP rejection, lock contention, `--no-verify`, and `DNS_TEST_DOMAIN`; review all 4 doc files for broken links, EN/FA symmetry, and zero stale command claims.

### Implementation for User Story 5

- [X] T018 [US5] Add non-blocking private/loopback IP advisory hint (`10.x`, `172.16-31.x`, `192.168.x`, `127.x`, `fc`/`fd`, `::1`) in `cmd_set` of `linux/bin/dns` reminding users of `--no-verify` / `DNS_TEST_DOMAIN` when public test domains cannot resolve on private networks
- [X] T019 [US5] Complete `linux/tests/test_dns.sh` covering: single `dns` command surface, zero legacy symlinks on install, root `install` and `uninstall` launchers (local, mock-`curl` remote, non-Linux rejection), `dns on` refusal when unset, IPv4/IPv6/mapped-IPv6 validation, leading-zero/hostname rejection, private-IP hint, `--no-verify`, `DNS_TEST_DOMAIN`, `flock` contention, all 3 backends (`openresolv`, `NetworkManager`, `systemd-resolved`), missing-binary fallback reversion (asserting `nmcli general reload conf`, `resolvectl revert`, and `resolvconf -d`), legacy & temp leftover cleanup, empty-dir `rmdir` (and preserving dir with unrelated file), and idempotent re-uninstall
- [X] T020 [P] [US5] Update `README.md` to document `dns <subcommand>`, private-DNS-first setup (`dns set` then `dns on`), `~/.config/dns/config`, remote/local `uninstall` (plus `--dry-run` and safer download-and-inspect option), legacy migration note, and updated link to `docs/linux.md`
- [X] T021 [P] [US5] Update `README.fa.md` symmetrically in Persian (preserving `<div dir="rtl">` wrapper and LTR code blocks) matching every section in `README.md`
- [X] T022 [P] [US5] Update `docs/linux.md` with complete technical breakdown of `install`, `uninstall`, `linux/install.sh`, `linux/uninstall.sh`, `linux/bin/dns`, exact file-touch table (zero persistent `/etc` files), environment variables (`DNS_*`), exit codes (`0`–`10`), reboot persistence, legacy cleanup, and manual reversion commands
- [X] T023 [P] [US5] Update `docs/linux.fa.md` symmetrically in Persian (preserving `<div dir="rtl">` wrapper and LTR code blocks) matching every section in `docs/linux.md`

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Remove superseded files and run full verification gates from `quickstart.md`.

- [X] T024 Remove superseded files `linux/bin/dnsctl` and `linux/tests/test_dnsctl.sh` once `linux/bin/dns` and `linux/tests/test_dns.sh` replace them
- [X] T025 Run syntax checks (`bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh`), executable permission checks, and full isolated test suite `bash linux/tests/test_dns.sh`
- [X] T026 Audit `README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md` for broken relative links and stale active references to `dns-on`/`dns-off`/`dns-set`/`dns-status`/`/etc/dnsctl.conf` (outside migration/legacy-cleanup notes and the `um-ellie/dnsctl` repo URL), and verify `git status` & `git diff --stat`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies — T001, T002, T003 run in parallel immediately.
- **Phase 2 (Foundational)**: Depends on T001 — T004 → T005 → T006 complete shared helpers in `linux/bin/dns`.
- **Phase 3 (US1 — P1 MVP)**: Depends on Phase 2 — T007–T009 touch `linux/bin/dns`; T010 (`install`) and T011 (`linux/install.sh`) run in parallel.
- **Phase 4 (US2 — P1)**: T012 (`linux/uninstall.sh`) can start immediately after T002 (independent file!); T013 (`cmd_uninstall` in `linux/bin/dns`) follows Phase 3.
- **Phase 5 (US3 — P1)**: Depends on Phase 3 & Phase 4 (T014 audits `linux/bin/dns`; T015 adds tests to `linux/tests/test_dns.sh`).
- **Phase 6 (US4 — P2)**: Depends on Phase 4 (T016 refines output in `linux/bin/dns`; T017 adds assertions in `linux/tests/test_dns.sh`).
- **Phase 7 (US5 — P3)**: T018–T019 finalize `linux/bin/dns` and `linux/tests/test_dns.sh`; T020–T023 (4 doc files) run fully in parallel!
- **Phase 8 (Polish)**: T024 deletes superseded files after replacement passes, then T025–T026 run full verification.

### Parallel Opportunities

- Phase 1: `T001`, `T002`, `T003` in parallel.
- Phase 3: `T010` (`install`) and `T011` (`linux/install.sh`) in parallel with `T007`–`T009` (`linux/bin/dns`).
- Phase 4: `T012` (`linux/uninstall.sh`) in parallel with `linux/bin/dns` work.
- Phase 7: `T020` (`README.md`), `T021` (`README.fa.md`), `T022` (`docs/linux.md`), `T023` (`docs/linux.fa.md`) all in parallel.

### Implementation Strategy

1. **MVP First**: Complete Phases 1–3 (`dns` single command + Home-first `dns set` + private-DNS-first `dns on` + clean `install`/`linux/install.sh`).
2. **Safety & Cleanup**: Complete Phase 4 (`uninstall` + self-contained `linux/uninstall.sh` + `dns uninstall` with `--dry-run` and post-uninstall verification).
3. **Hardening, Transparency & Docs**: Complete Phases 5–8 (Home/SUDO_USER/symlink tests, full transparency output, private-IP hint, bilingual EN/FA docs, delete old `dnsctl`/`test_dnsctl.sh`, run full verification).
