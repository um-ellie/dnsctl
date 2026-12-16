#!/usr/bin/env bash
# Minimal user-local installer for dnsctl (~/.local/bin).
set -euo pipefail

SRC_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${DNSCTL_BIN_DIR:-${HOME}/.local/bin}"

mkdir -p "$BIN_DIR"
install -m 0755 "$SRC_DIR/bin/dnsctl" "$BIN_DIR/dnsctl"
for cmd in dns-on dns-off dns-set dns-status; do
    ln -sf dnsctl "$BIN_DIR/$cmd"
done

printf 'Installed dnsctl to %s (commands: dns-on, dns-off, dns-set, dns-status).\n' "$BIN_DIR"
case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) printf 'Note: Add %s to your PATH (e.g., export PATH="$HOME/.local/bin:$PATH").\n' "$BIN_DIR" ;;
esac
