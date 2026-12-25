#!/usr/bin/env bash
# Minimal user-local installer for dns (~/.local/bin/dns, no legacy aliases).
set -euo pipefail

SRC_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${DNS_ROOT:-}"
BIN_DIR="${DNS_BIN_DIR:-${HOME}/.local/bin}"
CONFIG_DIR="${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/dns}"
CONFIG_FILE="${CONFIG_DIR}/config"

if [ ! -f "$SRC_DIR/bin/dns" ]; then
    printf '[FAIL] Source executable not found: %s/bin/dns\n' "$SRC_DIR" >&2
    exit 1
fi

mkdir -p "$BIN_DIR"
install -m 0755 "$SRC_DIR/bin/dns" "$BIN_DIR/dns"

printf '[OK] Installed %s\n' "$BIN_DIR/dns"
printf '[INFO] No shell startup files or system DNS settings were modified.\n'
printf '[INFO] Personal DNS config path: %s (created when you run '\''dns set <ip>'\'').\n' "$CONFIG_FILE"

legacy_found=()
for name in dnsctl dns-on dns-off dns-set dns-status; do
    if [ -e "$BIN_DIR/$name" ] || [ -L "$BIN_DIR/$name" ]; then
        legacy_found+=("$BIN_DIR/$name")
    fi
done
if [ -e "${ROOT}/etc/dnsctl.conf" ] || [ -L "${ROOT}/etc/dnsctl.conf" ]; then
    legacy_found+=("${ROOT}/etc/dnsctl.conf")
fi
if [ "${#legacy_found[@]}" -gt 0 ]; then
    printf '[WARN] Legacy files detected: %s\n' "${legacy_found[*]}"
    printf '[WARN] Run '\''./uninstall'\'' or '\''dns uninstall'\'' to clean legacy artifacts cleanly, then reinstall.\n'
fi

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) printf '[WARN] %s is not in your PATH. Add: export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR" ;;
esac

printf '[INFO] Next steps: dns set <ip> [ip...]  &&  dns on\n'
