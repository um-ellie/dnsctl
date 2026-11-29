# Research & Technical Decisions: Minimal Safe dnsctl Refactor

**Feature**: `002-minimal-safe-dnsctl` | **Date**: 2026-11-29

## 1. Exact Rollback State Capture & Restoration

- **Decision**: Capture the live active backend state (`prev_active` flag and `prev_servers` list read directly from the active backend entry) before mutating DNS, and execute a shared `rollback` handler on backend command failure, 3-retry lookup failure, or signal interruption while a mutation is in flight.
- **Rationale**: The prior implementation only removed the override if DNS was previously off and failed to capture or reapply prior active servers `A` during `dns-on`, and `dns-set` used `/etc/dnsctl.conf` instead of the active backend state. Reading active servers directly from `resolvconf -l dnsctl` (or `/run/resolvconf/interfaces/dnsctl`) or `/etc/NetworkManager/conf.d/99-dnsctl.conf` guarantees restoration of the exact pre-command runtime DNS state.
- **Alternatives considered**: Relying solely on `CFG_SERVERS` from `/etc/dnsctl.conf` — rejected because the config file may be missing, malformed, or out of sync with the currently active runtime override.

## 2. Concurrency Control via `flock`

- **Decision**: Acquire an exclusive non-blocking lock (`flock -n 9`) on `${DNSCTL_ROOT}/run/dnsctl.lock` for mutating commands (`dns-on`, `dns-off`, `dns-set`) after help handling and root elevation, returning distinct exit code `6` immediately if held. Create the lock file under `umask 077` and enforce `chmod 0600` so unprivileged local users cannot open it read-only to hold `flock`.
- **Rationale**: Prevents two concurrent commands from interleaving `resolvconf`/`nmcli` reloads or `dnsctl.conf` writes, and blocks unprivileged local lock-holding DoS. Using a dedicated open file descriptor (`9`) avoids race conditions from deleting lock files on exit; the kernel releases the lock automatically when the process terminates.
- **Alternatives considered**: PID files (`kill -0`) — rejected due to TOCTOU races and stale PID files after crashes. Blocking `flock` without timeout — rejected because the spec requires failing immediately with a clear message when locked. Leaving default `0644` permissions on the lock file — rejected because Linux `flock` succeeds on `O_RDONLY` descriptors.

## 3. Signal Handling & Atomic File Operations

- **Decision**: Enforce `set -euo pipefail`, track any temporary file path in a global `TMP_FILE`, maintain a `ROLLBACK_ARMED` flag during active DNS transitions, and trap `EXIT`, `INT`, `TERM`, and `HUP` to trigger rollback (if armed), clean up `TMP_FILE`, and exit with exit code `9` on signals. Perform config and NetworkManager drop-in writes via `mktemp` in the target directory + `chmod 0644` + `chown root:root` (when UID is 0) + `mv -f`.
- **Rationale**: Ensures Ctrl+C (`SIGINT`) or `SIGTERM` mid-apply never leaves a broken/partial DNS configuration or orphaned temp files in `/etc`. Using `chown` only when `id -u` equals `0` guarantees root ownership in production while keeping unprivileged `DNSCTL_ROOT` mock tests functional.
- **Alternatives considered**: Direct `>` redirection to `/etc/dnsctl.conf` — rejected because partial writes on interrupt or disk error corrupt configuration.

## 4. Lookup Verification with Retries

- **Decision**: Verify DNS resolution after every apply (`dns-on` or active `dns-set`) using `timeout 3 getent hosts example.com >/dev/null 2>&1`, retrying up to 3 attempts with a 1-second pause (`sleep 1`) between failed attempts.
- **Rationale**: `openresolv` and `NetworkManager` reloads can take a fraction of a second to propagate to `/etc/resolv.conf` or local resolver state. Three attempts with 1-second spacing avoid false rollbacks while bounding worst-case failure detection cleanly.
- **Alternatives considered**: Single `timeout 2` check — rejected because brief reload races caused false failures; longer 10s waits — rejected to keep commands responsive.

## 5. Graceful Config Recovery & Default Fallback

- **Decision**: Treat missing, empty, unreadable (`[ ! -r "$CONF_FILE" ]`), or malformed `/etc/dnsctl.conf` safely by resetting `CFG_SERVERS=""` without terminating; `dns-on` falls back to the built-in `cloudflare` preset (`1.1.1.1 1.0.0.1`) whenever `CFG_SERVERS` is empty.
- **Rationale**: Ensures corrupted or missing config never breaks `dns-off`, `dns-status`, or `dns-on`. Preserves strict validation on `dns-set` input while keeping runtime reads resilient.
- **Alternatives considered**: Aborting with an error on malformed config — rejected because it prevented `dns-off` and `dns-status` from running safely when config was damaged.

## 6. Minimal Scope & Single Mock-Root Testing

- **Decision**: Remove `systemd/dnsctl.service`, `boot-sync`, `--persist`, `--save`, `--delete`, `--list`, `pkexec`, and test-only env vars (`DNSCTL_SYSFS_NET`, `DNSCTL_TEST_DOMAIN`, `DNSCTL_TEST_ELEVATE`, `DNSCTL_LIB_ONLY`). Retain only `DNSCTL_ROOT` (defaulting to empty string `""`) for path prefixing, paired with `PATH` mock shims in `tests/test_dnsctl.sh`. Keep `dnsctl` strictly focused on DNS management without interface/tunnel heuristics.
- **Rationale**: Keeps `bin/dnsctl` readable, auditable, and simple with zero production-only test hooks, while supporting full isolated testing of `openresolv`, `NetworkManager`, `getent`, `flock`, `0600` lock permissions, and `sudo`.
- **Alternatives considered**: Keeping `DNSCTL_LIB_ONLY` unit sourcing — rejected as unnecessary complexity when direct CLI tests against `DNSCTL_ROOT` verify real end-to-end behavior.
