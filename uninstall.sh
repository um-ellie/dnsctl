#!/usr/bin/env bash
# Minimal uninstaller for dnsctl; runs dns-off first before removing files.
set -euo pipefail

ROOT="${DNSCTL_ROOT:-}"
BIN_DIR="${ROOT}/usr/local/bin"
CONF_FILE="${ROOT}/etc/dnsctl.conf"

if [ -z "$ROOT" ] && [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || { printf 'Error: Root privileges required and sudo is not installed.\n' >&2; exit 2; }
    exec sudo -- "$0" "$@"
fi

if [ -x "$BIN_DIR/dns-off" ]; then
    "$BIN_DIR/dns-off" >/dev/null 2>&1 || true
fi

rm -f "$BIN_DIR/dnsctl" "$BIN_DIR/dns-on" "$BIN_DIR/dns-off" "$BIN_DIR/dns-set" "$BIN_DIR/dns-status" "$CONF_FILE"
printf 'Uninstalled dnsctl and restored default DNS.\n'
