#!/usr/bin/env bash
# Deterministically sync generated blocks from linux/lib/shared.sh into standalone scripts.
# Usage: bash linux/scripts/sync-shared.sh [--check]
set -euo pipefail

CHECK_ONLY=0
case "${1:-}" in
    "") ;;
    --check) CHECK_ONLY=1 ;;
    -h|--help)
        printf 'Usage: %s [--check]\n' "$0"
        exit 0 ;;
    *)
        printf 'Error: Unknown option: %s\n' "$1" >&2
        exit 1 ;;
esac

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LINUX_DIR="$(CDPATH="" cd "$SCRIPT_DIR/.." && pwd)"
SHARED_FILE="$LINUX_DIR/lib/shared.sh"

[ -f "$SHARED_FILE" ] || { printf '[FAIL] Missing canonical source: %s\n' "$SHARED_FILE" >&2; exit 1; }

extract_section() {
    local section="$1" in_sec=0 line
    while IFS= read -r line || [ -n "$line" ]; do
        if [ "$line" = "# === SECTION: ${section} ===" ]; then
            in_sec=1
            continue
        elif [ "$line" = "# === END SECTION: ${section} ===" ]; then
            return 0
        fi
        if [ "$in_sec" -eq 1 ]; then
            printf '%s\n' "$line"
        fi
    done < "$SHARED_FILE"
    printf '[FAIL] Section not found in %s: %s\n' "$SHARED_FILE" "$section" >&2
    return 1
}

render_target() {
    local target="$1" line in_block=0 sec_name="" found=0
    while IFS= read -r line || [ -n "$line" ]; do
        if [[ "$line" =~ ^#\ BEGIN\ GENERATED:\ ([a-zA-Z0-9_-]+)$ ]]; then
            sec_name="${BASH_REMATCH[1]}"
            in_block=1
            found=$((found + 1))
            printf '%s\n' "$line"
            extract_section "$sec_name"
            continue
        elif [[ "$line" =~ ^#\ END\ GENERATED:\ ([a-zA-Z0-9_-]+)$ ]]; then
            if [ "$in_block" -eq 0 ] || [ "${BASH_REMATCH[1]}" != "$sec_name" ]; then
                printf '[FAIL] Mismatched END GENERATED marker in %s: %s\n' "$target" "$line" >&2
                return 1
            fi
            in_block=0
            sec_name=""
            printf '%s\n' "$line"
            continue
        fi
        if [ "$in_block" -eq 0 ]; then
            printf '%s\n' "$line"
        fi
    done < "$target"
    if [ "$in_block" -ne 0 ]; then
        printf '[FAIL] Unclosed BEGIN GENERATED marker in %s: %s\n' "$target" "$sec_name" >&2
        return 1
    fi
    if [ "$found" -eq 0 ]; then
        printf '[FAIL] No GENERATED markers found in %s\n' "$target" >&2
        return 1
    fi
}

TARGETS=(
    "$LINUX_DIR/install.sh"
    "$LINUX_DIR/uninstall.sh"
    "$LINUX_DIR/bin/dns"
)

DRIFT=0
TMP_OUT="$(mktemp)"
trap 'rm -f "$TMP_OUT"' EXIT

for target in "${TARGETS[@]}"; do
    render_target "$target" > "$TMP_OUT"
    if ! cmp -s "$target" "$TMP_OUT"; then
        if [ "$CHECK_ONLY" -eq 1 ]; then
            printf '[FAIL] Out of sync with linux/lib/shared.sh: %s\n' "$target" >&2
            diff -u "$target" "$TMP_OUT" >&2 || true
            DRIFT=1
        else
            mode="$(stat -c '%a' "$target")"
            cat "$TMP_OUT" > "$target"
            chmod "$mode" "$target"
            printf '[OK] Synced %s\n' "$target"
        fi
    elif [ "$CHECK_ONLY" -eq 0 ]; then
        printf '[SKIP] Already in sync: %s\n' "$target"
    fi
done

if [ "$CHECK_ONLY" -eq 1 ]; then
    if [ "$DRIFT" -ne 0 ]; then
        printf '[FAIL] Run '\''bash linux/scripts/sync-shared.sh'\'' to regenerate shared blocks.\n' >&2
        exit 1
    fi
    printf '[OK] All generated shared blocks are in sync with linux/lib/shared.sh.\n'
fi
