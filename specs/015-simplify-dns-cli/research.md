# Research: Simplify `dns` Linux CLI to Single Source of Truth

**Feature**: `015-simplify-dns-cli`
**Date**: 2026-12-29

## Decisions

### 1. Single-Source Uninstall Architecture

- **Decision**: Keep `run_uninstall` and its helper functions solely in `linux/bin/dns`. Remove `linux/lib/shared.sh` and `linux/scripts/sync-shared.sh` (and their empty parent directories if unused). Remove all `# BEGIN GENERATED:` / `# END GENERATED:` sync markers.
- **Rationale**: Eliminates three-way duplication across `linux/bin/dns`, `linux/uninstall.sh`, and `linux/lib/shared.sh` while removing the sync script overhead. Every uninstall bug fix or improvement happens in one place.
- **Alternatives considered**:
  - Sourcing `linux/lib/shared.sh` at runtime: Rejected because `dns` must remain a single self-contained installed binary at `~/.local/bin/dns` and remote uninstall downloads standalone file(s).
  - Keeping `linux/uninstall.sh` as a standalone copy: Rejected because it preserves the exact duplication this feature removes.

### 2. Local Uninstall Entry Points (`uninstall` and `linux/uninstall.sh`)

- **Decision**:
  - Root `uninstall` launcher checks OS (`Linux`), then in local-clone mode delegates directly to `exec bash "$SCRIPT_DIR/linux/bin/dns" uninstall "$@"`.
  - Keep `linux/uninstall.sh` as a minimal thin wrapper that delegates to `exec bash "$SCRIPT_DIR/bin/dns" uninstall "$@"` (zero duplicated uninstall logic) so existing invocations of `./linux/uninstall.sh` continue to work.
- **Rationale**: Preserves every documented entry point while ensuring all logic executes in `linux/bin/dns`. Fails cleanly with exit code `1` and an error message if `linux/bin/dns` is missing from a clone.
- **Alternatives considered**:
  - Deleting `linux/uninstall.sh`: Rejected because keeping a tiny delegating wrapper avoids breaking anyone invoking `linux/uninstall.sh` directly while still achieving single-source implementation.

### 3. Remote Uninstall When `dns` Is Already Deleted

- **Decision**: In remote mode (when `$SCRIPT_DIR/linux/bin/dns` is not present locally), root `uninstall` downloads `"$BASE_URL/linux/bin/dns"` into a temporary directory, validates it, and runs `bash "$TMP_DIR/dns" uninstall "$@"`. It does **not** rely on `~/.local/bin/dns` existing or being functional.
- **Rationale**: Downloading the single canonical executable gives remote uninstall the exact same code path as local uninstall, handles missing or broken installed binaries, and requires only one HTTP request.
- **Alternatives considered**:
  - Calling `~/.local/bin/dns` first and falling back to download: Rejected because it could run a stale/outdated installed version or fail unexpectedly on a corrupted binary, and adds branching without benefit.

### 4. Safe Download Validation & Temporary Directory Cleanup

- **Decision**:
  - Download every required file with `curl -fsSL` into a fresh `mktemp -d` directory with `trap 'rm -rf "$TMP_DIR"' EXIT`.
  - Before executing any downloaded file, verify it exists, is non-empty (`[ -s "$file" ]`), and passes `bash -n "$file"`.
  - Invoke downloaded scripts with `bash "$TMP_DIR/..." "$@"` (not `exec`) so the shell's `EXIT` trap always runs and removes `TMP_DIR`.
  - For remote `install`, download and validate **both** `linux/install.sh` and `linux/bin/dns` before executing `install.sh`.
- **Rationale**: `exec` replaces the current process and silently bypasses `trap ... EXIT`, leaking temporary directories. Validating non-emptiness and `bash -n` syntax after `curl -fsSL` ensures truncated or HTML/error-page partial downloads never execute and leave the system untouched.
- **Alternatives considered**:
  - Piping `curl` directly to `bash`: Rejected because a partial download executes before EOF and violates FR-009.
  - Requiring `sha256sum` against a fetched manifest: Rejected as unnecessary extra failure modes and moving parts for the current scope; `curl -fsSL` + non-empty + `bash -n` uses only built-in/existing tools and satisfies zero-new-dependency constraints.

### 5. Pinned Tagged Release Default URL

- **Decision**: Replace `main` in the default `BASE_URL` of both `install` and `uninstall` with a pinned release tag (`v1.0.0`):
  `BASE_URL="${DNS_BASE_URL:-https://raw.githubusercontent.com/um-ellie/dnsctl/v1.0.0}"`
- **Rationale**: The repository currently has no git tags (`git tag --list` is empty). Pinning to `v1.0.0` (to be tagged when releasing this change) satisfies FR-007 while preserving `DNS_BASE_URL` verbatim for local test servers, forks, and custom mirrors.
- **Alternatives considered**:
  - Pinning to a commit SHA: Less readable in docs and harder for users to understand than a semantic release tag.
  - Leaving `main`: Explicitly disallowed by FR-007.

### 6. Complete Legacy Artifact Removal

- **Decision**: Remove all `LEGACY_*` constants and all references to:
  - Legacy CLI binaries: `dnsctl`, `dns-on`, `dns-off`, `dns-set`, `dns-status`
  - Legacy backend/runtime artifacts: `dnsctl` openresolv interface, `99-dnsctl.conf`, `dnsctl.resolved.state`, `dnsctl.lock`, `dnsctl.conf`, and their `*.??????` atomic temp leftovers
  - Legacy ops: `legacy_status` and `remove_legacy` across all three backends (`openresolv`, `NetworkManager`, `systemd-resolved`)
  - Legacy warnings in `linux/install.sh`, `cmd_status`, `cmd_off`, and `print_help`
  - Legacy-specific assertions and `test_shared_sync_check` in `linux/tests/test_dns.sh`
- **Rationale**: Removes dead compatibility surface across install, status, off, uninstall, help text, tests, and docs while keeping all current (`dns`) artifact behavior intact.
- **Alternatives considered**:
  - Keeping only uninstall cleanup for legacy files: Explicitly disallowed by requirement 2 ("Remove all support for the legacy `dnsctl`, `dns-on`, `dns-off`, `dns-set` and `dns-status` artifacts, including detection, warnings and cleanup").

### 7. Testing Approach

- **Decision**: Use a lightweight local HTTP server (e.g., Python's stdlib `http.server` if available in test env, or a fake `curl` stub in `$PATH` in pure Bash so tests have zero external dependency beyond Bash) to test remote install/uninstall against `DNS_BASE_URL`.
- **Rationale**: A fake `curl` shim placed in a temporary test bin directory works with pure Bash (no network, no Python required, no port binding issues in sandboxes) and deterministically simulates:
  - Successful remote uninstall with `dns` installed
  - Successful remote uninstall with `dns` already deleted
  - Failed download (`curl` returns non-zero)
  - Partial/truncated download (first file succeeds, second fails; or empty/invalid-syntax file)
- **Alternatives considered**:
  - Local TCP server: Harder to run deterministically across restricted environments and introduces a non-Bash test dependency.
