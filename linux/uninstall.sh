#!/usr/bin/env bash
# Minimal user-local uninstaller for dnsctl; runs dns-off first if active.
set -euo pipefail

ROOT="${DNSCTL_ROOT:-}"
BIN_DIR="${DNSCTL_BIN_DIR:-${HOME}/.local/bin}"

remove_privileged_file() {
    local target="$1"
    [ -e "$target" ] || return 0
    if [ -w "$(dirname "$target")" ]; then
        rm -f "$target"
    elif command -v sudo >/dev/null 2>&1; then
        sudo rm -f "$target" >/dev/null 2>&1 || true
    fi
}

if [ -x "$BIN_DIR/dnsctl" ]; then
    "$BIN_DIR/dnsctl" _purge >/dev/null 2>&1 || true
else
    remove_privileged_file "${ROOT}/etc/dnsctl.conf"
    remove_privileged_file "${ROOT}/run/dnsctl.lock"
    remove_privileged_file "${ROOT}/run/dnsctl.resolved.state"
    remove_privileged_file "${ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf"
fi

rm -f "$BIN_DIR/dnsctl" "$BIN_DIR/dns-on" "$BIN_DIR/dns-off" "$BIN_DIR/dns-set" "$BIN_DIR/dns-status"

printf 'Uninstalled dnsctl and restored default DNS.\n'
