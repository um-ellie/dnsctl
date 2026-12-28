# Research: Ephemeral NetworkManager Overrides & Reliable `systemd-resolved` Mode

**Feature**: `017-ephemeral-nm-resolved`
**Date**: 2026-12-29

## Decisions

### 1. Ephemeral NetworkManager Override Directory

- **Decision**: Move active NetworkManager drop-ins from `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf` to `${ROOT}/run/NetworkManager/conf.d/99-dns.conf`.
- **Rationale**: NetworkManager natively reads drop-in files under `/run/NetworkManager/conf.d/` with higher runtime priority than `/etc`, and `/run` is a tmpfs cleared on every reboot—delivering ephemeral overrides with zero permanent system services or hooks.
- **Alternatives considered**:
  - Writing to `/etc` and adding a systemd shutdown service to delete it: Rejected by constraint "no permanent system services or hooks".

### 2. Safe Migration of Old `/etc/NetworkManager/conf.d/99-dns.conf`

- **Decision**: Only treat `${ROOT}/etc/NetworkManager/conf.d/99-dns.conf` as tool-managed if it is a regular non-symlink file whose first line exactly matches `# Managed by dns; do not edit manually.`. Remove matching files safely on `on` (NetworkManager), `off`, and `uninstall`; if the file exists without the marker (or is a symlink), leave it untouched and print a warning.
- **Rationale**: Guarantees the tool never destroys user-authored or third-party NetworkManager configuration.
- **Alternatives considered**:
  - Unconditionally deleting `/etc/NetworkManager/conf.d/99-dns.conf`: Unsafe and violates FR-004/FR-005.

### 3. Routing All Queries in `systemd-resolved` Mode

- **Decision**: When applying custom DNS to the target link `<iface>` under `systemd-resolved`, configure all three:
  1. `resolvectl dns <iface> <servers...>`
  2. `resolvectl domain <iface> "~."`
  3. `resolvectl default-route <iface> yes`
- **Rationale**: Setting only `resolvectl dns` allows `systemd-resolved` to split or send queries to DNS servers on other links with matching domains or default-route priority. Setting catch-all routing domain `~.` and `default-route yes` directs all queries to the chosen servers.
- **Alternatives considered**:
  - Changing `/etc/systemd/resolved.conf`: Rejected because it modifies a persistent `/etc` file and would require restarting `systemd-resolved`.

### 4. Showing Real Upstream Servers Instead of `127.0.0.53`

- **Decision**: In `cmd_status`, filter out `systemd-resolved` stub addresses (`127.0.0.53`, `127.0.0.54`) when parsing `/etc/resolv.conf`. When no non-stub nameservers remain, read upstream servers from the active override state (when `on`) or from `resolvectl dns` output (stripping link headers and stub addresses).
- **Rationale**: On modern Linux desktops `/etc/resolv.conf` points to `127.0.0.53`, which gives users no visibility into which DNS servers are actually used.

### 5. Exact Link State Snapshot & Restoration in `systemd-resolved`

- **Decision**: Before mutating a link that does not already have an active `dns.resolved.state` snapshot, capture:
  - `PREV_DNS` from `resolvectl dns <iface>`
  - `PREV_DOMAINS` from `resolvectl domain <iface>`
  - `PREV_DEFAULT_ROUTE` from `resolvectl default-route <iface>`
  - `PREV_CAPTURED=1` if capture succeeded (else `0`)
  Preserve the original `PREV_*` snapshot across repeated active `dns set` updates on the same link. On `off` or rollback, run `resolvectl revert <iface>` and re-apply `PREV_*` if `PREV_CAPTURED=1`. If `PREV_CAPTURED != 1` or any restore step fails, return non-zero, state honestly that exact restoration could not be guaranteed, and print the manual recovery command.
- **Rationale**: Ensures `dns off` returns the link to the exact pre-`dns` configuration (not just wiping custom/DHCP settings) and never falsely claims exact restoration succeeded.

### 6. Security Trade-Off Documentation

- **Decision**: Document clearly in `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md` that installing `dns` in `$HOME/.local/bin/dns` and running it with `sudo` means any program running as that user could modify the executable before it is elevated.
- **Rationale**: Transparent risk disclosure lets users make an informed choice (e.g., inspecting permissions or choosing where they install/run).
