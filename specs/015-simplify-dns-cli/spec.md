# Feature Specification: Simplify `dns` Linux CLI to Single Source of Truth

**Feature Branch**: `015-simplify-dns-cli`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "Simplify the codebase of the existing 'dns' Linux CLI so that every behavior is implemented in exactly one place, without changing what users can do (except for the legacy removal below). Why: the uninstall logic is currently duplicated across the main executable, the standalone uninstaller, and a shared source file, and kept consistent by a sync script. This makes every fix costly and error-prone."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Single-Source Uninstall via Any Entry Point (Priority: P1)

A Linux user uninstalls `dns` using any supported entry point: running `dns uninstall`, running the local `./uninstall` launcher (or `linux/uninstall.sh`) from a cloned repository, or running the remote uninstall command. Regardless of which entry point they choose—and even if the installed `dns` command has already been deleted before running remote uninstall—they get identical uninstall behavior, output format, `--dry-run` preview, exit codes, and post-uninstall verification, all powered by one canonical uninstall implementation.

**Why this priority**: Eliminating duplicated uninstall logic is the core motivation of this change. Every future fix to uninstall must be made in exactly one place and automatically apply to all entry points, while preserving recovery when the user-installed binary is missing.

**Independent Test**: Run uninstall through (a) the installed `dns uninstall`, (b) the local uninstaller launcher, and (c) the remote uninstaller both with and without an installed `dns` command (including `--dry-run` and error/incomplete-removal cases). Confirm identical output messages, exit codes, and final cleanliness verification across all paths.

**Acceptance Scenarios**:

1. **Given** `dns` is installed with active DNS settings and user configuration, **When** the user runs `dns uninstall`, **Then** active DNS overrides are reverted, current `dns` artifacts are removed, empty config directory is removed, verification passes, and exit code is `0`.
2. **Given** `dns` is installed and the user runs the local uninstall entry point from a repository clone, **When** uninstall runs (with or without `--dry-run`), **Then** it invokes the single canonical executable's uninstall command and produces the same output, side effects (none for `--dry-run`), and exit code as running `dns uninstall` directly.
3. **Given** the user runs remote uninstall when `dns` is still installed, **When** remote uninstall executes, **Then** it obtains the canonical executable and runs its uninstall command to cleanly revert and remove all current `dns` artifacts.
4. **Given** the installed `dns` command has already been deleted, **When** the user runs remote uninstall with remaining config files or active DNS overrides, **Then** remote uninstall still obtains the canonical executable, runs its uninstall command, reverts remaining overrides, removes remaining files, verifies cleanliness, and exits `0` (or exits `1` with manual recovery guidance if anything cannot be reverted or removed).
5. **Given** no `dns` files or overrides exist, **When** uninstall runs from any entry point, **Then** it reports that nothing needed removal and exits `0` (idempotent).

---

### User Story 2 - Legacy `dnsctl` Artifact Support Removed (Priority: P2)

A Linux user installing, checking status of, turning off, or uninstalling `dns` interacts only with the current `dns` CLI and its own files and network-manager artifacts. The tool no longer detects, warns about, reverts, or deletes legacy `dnsctl`, `dns-on`, `dns-off`, `dns-set`, or `dns-status` commands or legacy `dnsctl` configuration, state, drop-in, or lock files.

**Why this priority**: Legacy compatibility adds branching, constants, warnings, and extra test burden across the entire codebase. Removing it shrinks the maintenance surface and matches the single-purpose `dns` CLI.

**Independent Test**: Place legacy `dnsctl`, `dns-on`, `dns-off`, `dns-set`, and `dns-status` files (plus legacy config/state/lock/drop-in files) in a test environment. Run install, status, off, and uninstall. Confirm none of them warn about, modify, or delete the legacy files, while all current `dns` files continue to be managed normally.

**Acceptance Scenarios**:

1. **Given** legacy files (`dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`, or legacy `dnsctl` config files) exist on disk, **When** the user runs the installer, **Then** `dns` is installed normally and no legacy warning is printed.
2. **Given** legacy `dnsctl` artifacts or overrides exist, **When** the user runs `dns status` or `dns off`, **Then** no legacy detection warning is emitted and `dns off` operates solely on current `dns` overrides.
3. **Given** legacy files and current `dns` files coexist, **When** the user runs uninstall from any entry point, **Then** current `dns` artifacts are reverted and removed, and all legacy files remain untouched without warnings or errors.
4. **Given** the user views `--help` output or documentation, **When** reading descriptions of install, status, off, or uninstall, **Then** no claims of legacy cleanup or legacy alias handling remain.

---

### User Story 3 - Pinned Release Downloads & Safe Failure Handling (Priority: P2)

A Linux user runs the remote installer or remote uninstaller. By default, both download files from a pinned tagged release rather than the moving `main` branch, while continuing to honor the existing base URL override for testing or custom mirrors. If any download fails or is incomplete/partial, nothing is executed and the user's system remains completely unchanged.

**Why this priority**: Pulling executable code from a moving branch creates drift and unpredictable behavior. Failing closed on partial or broken downloads protects the user's system from executing truncated or wrong scripts.

**Independent Test**:
- Confirm remote install and uninstall default to a tagged release URL (not `main`) and respect `DNS_BASE_URL` when set.
- Simulate a failed download (e.g., unreachable host or HTTP error) and a partial/truncated download (e.g., missing file or incomplete content) against a local mock URL via `DNS_BASE_URL`. Confirm non-zero exit status, clear error output, no script execution, and zero changes to existing installed files, config, or DNS state.

**Acceptance Scenarios**:

1. **Given** no base URL override is set, **When** remote install or remote uninstall runs, **Then** it downloads from the default tagged release URL rather than the `main` branch.
2. **Given** `DNS_BASE_URL` is set to a custom URL (such as a local mirror or test server), **When** remote install or remote uninstall runs, **Then** all downloads use that override URL instead of the default release URL.
3. **Given** a remote download fails (network error, missing file, or non-success HTTP response), **When** remote install or remote uninstall runs, **Then** it exits with a non-zero status, executes no downloaded code, cleans up any temporary files, and leaves installed files, config, and DNS state unchanged.
4. **Given** a remote download is partial or truncated (e.g., one required file downloads and another fails, or a file finishes incomplete), **When** remote install or remote uninstall runs, **Then** it refuses to execute anything, cleans up temporary files, exits with a non-zero status, and leaves the system unchanged.

---

### User Story 4 - Up-to-Date Documentation and Test Suite (Priority: P3)

A user or contributor reads `README.md`, `README.fa.md`, `docs/linux.md`, or `docs/linux.fa.md` and runs the test suite. Every document accurately describes the simplified single-source architecture, the absence of legacy support, and the tagged-release default download URL (plus the `DNS_BASE_URL` override). Tests cover all retained behaviors, remove tests for dropped legacy behavior, and add automated verification for remote uninstall (with and without an installed `dns` command) and failed/partial downloads.

**Why this priority**: Accurate bilingual documentation and targeted test coverage keep users from relying on removed behavior and ensure the new invariants stay verified.

**Independent Test**: Run the full automated test suite and review all four documentation files to confirm consistency with the implemented CLI behavior.

**Acceptance Scenarios**:

1. **Given** the automated test suite runs, **When** all tests execute, **Then** all retained behavior tests pass, all legacy-only tests are removed, and new tests verify remote uninstall with `dns` installed, remote uninstall without `dns` installed, and failed/partial download safety.
2. **Given** a user reads `README.md`, `README.fa.md`, `docs/linux.md`, or `docs/linux.fa.md`, **When** checking install, uninstall, release URL, override variable, or artifact descriptions, **Then** all four documents agree with the actual behavior and contain no outdated references to legacy artifacts, the removed shared source file, or the sync script.

---

### Edge Cases

- What happens when remote uninstall runs and the local installed `dns` binary is missing, corrupted, or non-executable? It still obtains the canonical executable from the release URL (or `DNS_BASE_URL`) and runs its uninstall command without depending on the installed copy.
- What happens when remote install downloads the installer script successfully, fails to download the main `dns` executable (or vice versa)? Neither file is executed; temporary files are cleaned up; the system is unchanged.
- What happens when a downloaded file is empty or truncated mid-transfer? It is treated as a failed/partial download, never executed, temporary files are cleaned up, and a non-zero exit code is returned.
- What happens when the user passes `--dry-run` or `-h`/`--help` to any uninstall entry point? The exact same dry-run preview or help behavior is produced without modifying files or DNS settings.
- What happens when the local uninstall entry point is run inside a repository clone whose `linux/bin/dns` is missing or unreadable? It fails cleanly with a clear error message and non-zero exit code without attempting unintended fallbacks.
- What happens when uninstall cannot revert an active override or remove a protected file? It reports the failure, lists remaining items with manual recovery commands, and exits with status `1`—matching existing behavior.
- What happens when non-empty unrelated files exist inside the user config directory? Uninstall removes only `dns`'s own config file and temp leftovers and preserves the directory and unrelated files.
- What happens when `dns` is run on a non-Linux OS via the root `install` or `uninstall` launcher? It continues to reject unsupported operating systems with a clear error message and non-zero exit code.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The main `dns` executable MUST be the single source of truth for all uninstall logic (reverting active DNS overrides, removing current `dns` files and temp leftovers, handling `--dry-run`, performing post-uninstall verification, reporting manual recovery hints, and returning exit codes).
- **FR-002**: The local uninstall entry points (`uninstall` launcher and `linux/uninstall.sh`, if retained as a thin wrapper) MUST delegate uninstall execution exclusively to the main `dns` executable rather than duplicating uninstall logic.
- **FR-003**: The remote uninstall entry point MUST obtain the main `dns` executable and run its uninstall command, and MUST succeed even when the user's installed `dns` command has already been deleted.
- **FR-004**: The duplicated shared source file (`linux/lib/shared.sh`) and the sync script (`linux/scripts/sync-shared.sh`) MUST be removed from the repository, and no generated-block sync markers or duplicate uninstall implementations may remain.
- **FR-005**: All support for legacy `dnsctl`, `dns-on`, `dns-off`, `dns-set`, and `dns-status` artifacts—and associated legacy `dnsctl` config, drop-in, resolved-state, lock, and openresolv interface artifacts—MUST be removed, including detection, warnings, reversion, and cleanup across install, status, off, uninstall, help text, and tests.
- **FR-006**: Existing user-facing behavior for all retained (non-legacy) commands and artifacts—including uninstall output messages, `--dry-run` behavior, exit codes, idempotency, empty-directory cleanup, non-empty directory preservation, and post-uninstall verification—MUST remain unchanged.
- **FR-007**: Remote install and remote uninstall entry points MUST default to downloading from a pinned tagged release URL rather than the moving `main` branch.
- **FR-008**: Remote install and remote uninstall entry points MUST continue to honor the existing `DNS_BASE_URL` environment variable override when provided.
- **FR-009**: If any remote download fails or produces a partial/empty/incomplete file, the launcher MUST NOT execute any downloaded content, MUST remove temporary artifacts, MUST report an error, and MUST exit with a non-zero status leaving the system unchanged.
- **FR-010**: Automated tests for retained behaviors MUST continue to pass; tests specifically covering removed legacy behavior MUST be deleted; new automated tests MUST cover (a) remote uninstall when `dns` is installed, (b) remote uninstall when `dns` is already deleted, and (c) failed and partial download handling.
- **FR-011**: `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` MUST be updated to accurately reflect the single-source design, removal of legacy support, tagged-release default URL, and `DNS_BASE_URL` override behavior.
- **FR-012**: All solution behavior MUST stay within existing constraints: pure Bash, no new mandatory runtime dependencies, user-local installation only, and all code and comments written in English.

### Key Entities

- **Canonical `dns` Executable**: The single user-facing CLI that implements DNS management and uninstall behavior directly.
- **Install Entry Points**: Local and remote launchers that place the canonical `dns` executable in the user-local binary directory without adding legacy aliases or warnings.
- **Uninstall Entry Points**: Local and remote launchers that obtain the canonical `dns` executable and delegate to its uninstall command.
- **Current (Non-Legacy) Artifacts**: Active DNS overrides (`openresolv`, `NetworkManager`, `systemd-resolved`), runtime state/lock files and atomic temp leftovers owned by `dns`, the user-local `dns` binary, and the user's `dns` config file and temp leftovers.
- **Release Download Source**: The default pinned tagged release base URL, overridable via `DNS_BASE_URL`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Exactly 1 file in the repository contains the uninstall implementation logic; 0 duplicated shared-source or sync helper files remain.
- **SC-002**: 0 references to legacy `dnsctl` / `dns-on` / `dns-off` / `dns-set` / `dns-status` support (detection, warnings, or cleanup) remain in executable code, help text, tests, or user documentation.
- **SC-003**: 100% of uninstall entry points (installed command, local launcher, remote launcher with command present, remote launcher with command deleted) produce matching output, `--dry-run` behavior, exit codes, and post-uninstall verification on equivalent system states.
- **SC-004**: 100% of simulated failed or partial remote downloads exit non-zero, execute 0 downloaded commands, and leave pre-existing files and DNS state completely unchanged.
- **SC-005**: 100% of retained tests and new tests (remote uninstall with/without installed command, failed/partial downloads) pass without requiring new mandatory dependencies.
- **SC-006**: All 4 user documentation files (`README.md`, `README.fa.md`, `docs/linux.md`, `docs/linux.fa.md`) agree with the implemented behavior regarding architecture, legacy removal, tagged release default, and `DNS_BASE_URL` override.

## Assumptions

- The repository currently has no git tags yet; an explicit initial release tag (for example, `v1.0.0`) will be chosen during planning/release as the default pinned tag in the remote URLs, replacing `main`.
- Existing environment variables for path overrides (`DNS_ROOT`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`, `DNS_BASE_URL`) remain supported and unchanged in meaning so existing workflows and tests continue to work.
- All user-visible output prefixes (`[OK]`, `[SKIP]`, `[WARN]`, `[FAIL]`, `[DRY-RUN]`, `[INFO]`) and exit code meanings for retained behavior remain unchanged.
- Non-Linux operating systems remain explicitly unsupported.
- Historical specification folders under `specs/001-*` through `specs/014-*` are archived records and are not rewritten as part of this feature.
- Verification of "a failed or partial download leaves the system unchanged" includes confirming that neither a truncated file nor a partially fetched pair of files is executed, and that temporary directories created during download are removed on exit.
