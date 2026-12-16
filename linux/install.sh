#!/usr/bin/env bash
# Minimal installer for dnsctl.
set -euo pipefail

SRC_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${DNSCTL_ROOT:-}"
BIN_DIR="${ROOT}/usr/local/bin"
CONF_FILE="${ROOT}/etc/dnsctl.conf"

if [ -z "$ROOT" ] && [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || { printf 'Error: Root privileges required and sudo is not installed.\n' >&2; exit 2; }
    exec sudo -- "$0" "$@"
fi

mkdir -p "$BIN_DIR" "${ROOT}/etc"
install -m 0755 "$SRC_DIR/bin/dnsctl" "$BIN_DIR/dnsctl"
for cmd in dns-on dns-off dns-set dns-status; do
    ln -sf dnsctl "$BIN_DIR/$cmd"
done

if [ ! -f "$CONF_FILE" ]; then
    printf '# dnsctl configuration\nSERVERS=""\n' > "$CONF_FILE"
    chmod 0644 "$CONF_FILE"
    [ -z "$ROOT" ] && [ "$(id -u)" -eq 0 ] && chown 0:0 "$CONF_FILE"
fi

printf 'Installed dnsctl to %s (commands: dns-on, dns-off, dns-set, dns-status).\n' "$BIN_DIR"
