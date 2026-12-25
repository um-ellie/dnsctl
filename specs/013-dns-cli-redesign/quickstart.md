# Quickstart Validation Guide: Unified `dns` CLI Redesign

**Feature**: `013-dns-cli-redesign`  
**Date**: 2026-12-25  
**Contracts**: [cli-contract.md](contracts/cli-contract.md), [installer-contract.md](contracts/installer-contract.md)  
**Data Model**: [data-model.md](data-model.md)

## 1. Automated Isolated Test Suite (Safe — Never Touches Host DNS)

Run from the repository root after implementation:

```bash
bash -n install uninstall linux/install.sh linux/uninstall.sh linux/bin/dns linux/tests/test_dns.sh
bash linux/tests/test_dns.sh
```

Expected: Zero syntax errors and 100% passing assertions covering:
- Unified `dns <subcommand>` surface and help output (`on`, `off`, `set`, `status`, `presets`, `uninstall`, `help`).
- Installer places only `$DNS_BIN_DIR/dns` (zero legacy `dnsctl`/`dns-*` symlinks) and prints transparent change summary without modifying shell rc files or system DNS.
- `dns on` refuses with exit `5` when no personal DNS is configured (never falls back to `cloudflare`).
- `dns set <ip...>` writes `$DNS_CONFIG_DIR/config` (`0600`) without `sudo` when inactive and rejects invalid IPs / leading-zero octets / hostnames before touching any file.
- `SUDO_USER` Home resolution reads the invoking user's config when elevated and refuses symlink config targets.
- Full switching, verification, and exact rollback across `openresolv`, `NetworkManager`, and `systemd-resolved` (apply failure, lookup failure, write failure, signal interruption).
- Private/loopback IP advisory hint and `--no-verify` / `DNS_TEST_DOMAIN` behavior.
- Concurrent lock protection (`/run/dns.lock`).
- `dns uninstall` and standalone `linux/uninstall.sh` (including `--dry-run`, remote `uninstall` launcher via mock `curl`, non-Linux rejection, missing-binary fallback verifying `nmcli general reload conf` / `resolvectl revert` / `resolvconf -d`, legacy artifact & temp leftover cleanup, empty-dir `rmdir`, spaces in Home path, and honest non-zero failure when cleanup cannot complete).

## 2. End-to-End Local Smoke Check (Optional on Isolated `DNS_ROOT`)

Using temporary directories for `HOME`, `DNS_BIN_DIR`, `DNS_CONFIG_DIR`, and `DNS_ROOT`:
1. Install via `./install` and confirm only `dns` exists in `$DNS_BIN_DIR` with transparent output.
2. Run `dns on` before setting DNS and verify refusal (exit `5`) with instruction to run `dns set <ip>`.
3. Run `dns set 10.0.0.2 10.0.0.3` and confirm `$DNS_CONFIG_DIR/config` exists (`0600`), no `/etc/dnsctl.conf` is created, and zero elevation was requested.
4. Run `dns status --fast` and confirm `Saved`, `Config`, `Custom DNS : off`, and `Lookup : skipped`.
5. Run `./uninstall --dry-run` and confirm every planned step is prefixed with `[DRY-RUN]` and nothing is removed.
6. Run `./uninstall` and confirm post-uninstall verification prints `[OK] Verified: ...` and exit `0`, and re-running `./uninstall` prints `[SKIP] Nothing to remove; system is already clean.`.

## 3. Remote Link Check (Post-Push)

After pushing to the repository branch:
- Remote install: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/install | bash`
- Remote uninstall preview: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash -s -- --dry-run`
- Remote uninstall: `curl -fsSL https://raw.githubusercontent.com/um-ellie/dnsctl/main/uninstall | bash`

## 4. Documentation Consistency Audit

Confirm `README.md`, `README.fa.md`, `docs/linux.md`, and `docs/linux.fa.md`:
- Use `dns <subcommand>` consistently (mention `dnsctl` / `dns-*` only in migration/legacy-cleanup notes and the GitHub repo URL).
- Document `~/.config/dns/config`, `~/.local/bin/dns`, zero persistent `/etc` files, remote & local uninstall, `--dry-run`, and manual reversion for all 3 managers.
- Contain zero broken relative Markdown links.
