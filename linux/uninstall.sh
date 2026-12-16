#!/usr/bin/env bash
# Minimal user-local uninstaller for dnsctl; runs dns-off first if active.
set -euo pipefail

ROOT="${DNSCTL_ROOT:-}"
BIN_DIR="${DNSCTL_BIN_DIR:-${HOME}/.local/bin}"
CONF_FILE="${ROOT}/etc/dnsctl.conf"
LOCK_FILE="${ROOT}/run/dnsctl.lock"
RESOLVED_STATE="${ROOT}/run/dnsctl.resolved.state"
NM_DROPIN="${ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf"

remove_privileged_file() {
    local target="$1"
    [ -e "$target" ] || return 0
    if [ -w "$(dirname "$target")" ]; then
        rm -f "$target"
    elif command -v sudo >/dev/null 2>&1; then
        sudo rm -f "$target" >/dev/null 2>&1 || true
    fi
}

if [ -x "$BIN_DIR/dns-status" ] && [ -x "$BIN_DIR/dns-off" ]; then
    if "$BIN_DIR/dns-status" 2>/dev/null | grep -q '^Custom DNS : on$'; then
        "$BIN_DIR/dns-off" >/dev/null 2>&1 || true
    fi
fi

rm -f "$BIN_DIR/dnsctl" "$BIN_DIR/dns-on" "$BIN_DIR/dns-off" "$BIN_DIR/dns-set" "$BIN_DIR/dns-status"

remove_privileged_file "$CONF_FILE"
remove_privileged_file "$LOCK_FILE"
remove_privileged_file "$RESOLVED_STATE"
remove_privileged_file "$NM_DROPIN"

printf 'Uninstalled dnsctl and restored default DNS.\n'
