#!/usr/bin/env bash
# Minimal user-local installer for dns (~/.local/bin/dns) + Bash completion.
set -euo pipefail

SRC_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${DNS_BIN_DIR:-${HOME}/.local/bin}"
CONFIG_DIR="${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/dns}"
CONFIG_FILE="${CONFIG_DIR}/config"
COMPLETION_FILE="${DNS_COMPLETION_FILE:-${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion/completions/dns}"
CURRENT_CLI_NAME="dns"

if [ ! -f "$SRC_DIR/bin/dns" ]; then
    printf '[FAIL] Source executable not found: %s/bin/dns\n' "$SRC_DIR" >&2
    exit 1
fi

mkdir -p "$BIN_DIR"
install -m 0755 "$SRC_DIR/bin/dns" "$BIN_DIR/$CURRENT_CLI_NAME"

mkdir -p "$(dirname "$COMPLETION_FILE")"
"$BIN_DIR/$CURRENT_CLI_NAME" completion bash > "$COMPLETION_FILE"
chmod 0644 "$COMPLETION_FILE"

printf '[OK] Installed %s\n' "$BIN_DIR/$CURRENT_CLI_NAME"
printf '[OK] Installed Bash completion %s\n' "$COMPLETION_FILE"
printf '[INFO] No shell startup files or system DNS settings were modified.\n'
printf '[INFO] Personal DNS config path: %s (created when you run '\''dns set <ip>'\'').\n' "$CONFIG_FILE"

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) printf '[WARN] %s is not in your PATH. Add: export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR" ;;
esac

printf '[INFO] Next steps: dns set <ip> [ip...]  &&  dns on\n'
