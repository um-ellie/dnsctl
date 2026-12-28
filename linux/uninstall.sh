#!/usr/bin/env bash
# Thin wrapper delegating uninstall to the single source of truth (linux/bin/dns).
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DNS_BIN="$SCRIPT_DIR/bin/dns"

if [ ! -f "$DNS_BIN" ]; then
    printf '[FAIL] Main executable not found: %s\n' "$DNS_BIN" >&2
    exit 1
fi

exec bash "$DNS_BIN" uninstall "$@"
