#!/usr/bin/env bash
# Minimal user-local uninstaller for dnsctl; runs dns-off first if active.
set -euo pipefail

ROOT="${DNSCTL_ROOT:-}"
BIN_DIR="${DNSCTL_BIN_DIR:-${HOME}/.local/bin}"
CONF_FILE="${ROOT}/etc/dnsctl.conf"

if [ -x "$BIN_DIR/dns-status" ] && [ -x "$BIN_DIR/dns-off" ]; then
    if "$BIN_DIR/dns-status" 2>/dev/null | grep -q '^Custom DNS : on$'; then
        "$BIN_DIR/dns-off" >/dev/null 2>&1 || true
    fi
fi

rm -f "$BIN_DIR/dnsctl" "$BIN_DIR/dns-on" "$BIN_DIR/dns-off" "$BIN_DIR/dns-set" "$BIN_DIR/dns-status"

if [ -e "$CONF_FILE" ]; then
    if [ -w "$(dirname "$CONF_FILE")" ]; then
        rm -f "$CONF_FILE"
    elif command -v sudo >/dev/null 2>&1; then
        sudo rm -f "$CONF_FILE" >/dev/null 2>&1 || true
    fi
fi

printf 'Uninstalled dnsctl and restored default DNS.\n'
