#!/usr/bin/env bash
# Minimal user-local installer for dns (~/.local/bin/dns) + Bash completion.
# Transactional: stages binary + completion + manifest, verifies them, then
# renames into place; any failure rolls back every replaced file.
set -euo pipefail

EXPECTED_VERSION="v1.0.2"
SRC_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CURRENT_CLI_NAME="dns"

usage() {
    printf 'Usage: install [--dry-run] [--force] [--no-completion] [-h|--help]\n'
    printf 'Install dns %s into ${DNS_BIN_DIR:-~/.local/bin} with Bash completion.\n' "$EXPECTED_VERSION"
    printf '  --dry-run        Print the install plan without changing anything\n'
    printf '  --force          Replace a foreign or newer existing dns command\n'
    printf '  --no-completion  Skip installing Bash completion\n'
}

DRY_RUN=0
FORCE=0
NO_COMPLETION=0
while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --dry-run) DRY_RUN=1; shift ;;
        --force) FORCE=1; shift ;;
        --no-completion) NO_COMPLETION=1; shift ;;
        *)
            printf '[FAIL] Unknown installer argument: %s\n' "$1" >&2
            usage >&2
            exit 1 ;;
    esac
done

fail() { printf '[FAIL] %s\n' "$1" >&2; exit 1; }

[ -n "${HOME:-}" ] || fail "HOME is not set; cannot determine the user-local install location."
if [ "${EUID:-$(id -u)}" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ] && [ "$FORCE" -ne 1 ]; then
    fail "Refusing to install into root's Home under sudo (SUDO_USER=$SUDO_USER). Run ./install as your normal user, or pass --force."
fi

BIN_DIR="${DNS_BIN_DIR:-${HOME}/.local/bin}"
CONFIG_DIR="${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/dns}"
CONFIG_FILE="${CONFIG_DIR}/config"
COMPLETION_FILE="${DNS_COMPLETION_FILE:-${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion/completions/dns}"
# The manifest is anchored under Home (not XDG) so a plain `dns uninstall`
# always finds custom install locations.
MANIFEST_FILE="${DNS_MANIFEST_FILE:-${HOME}/.local/share/dns/install-manifest}"
BIN_FILE="${BIN_DIR}/${CURRENT_CLI_NAME}"
SRC_BIN="${SRC_DIR}/bin/dns"

for p in "$BIN_DIR" "$CONFIG_DIR" "$COMPLETION_FILE" "$MANIFEST_FILE"; do
    case "$p" in
        /*) ;;
        *) fail "Install paths must be absolute (got: $p). Check DNS_BIN_DIR/DNS_CONFIG_DIR/DNS_COMPLETION_FILE/XDG variables." ;;
    esac
    case "$p" in
        *$'\n'*) fail "Install paths must not contain newlines." ;;
    esac
    case "/$p/" in
        */../*) fail "Install paths must not contain '..' components (got: $p)." ;;
    esac
done

[ -f "$SRC_BIN" ] || fail "Source executable not found: $SRC_BIN"
bash -n "$SRC_BIN" 2>/dev/null || fail "Source executable fails syntax check: $SRC_BIN"
SRC_VERSION="$(sed -n 's/^DNS_VERSION="\(.*\)"$/\1/p' "$SRC_BIN" | head -n 1)"
[ "$SRC_VERSION" = "$EXPECTED_VERSION" ] || fail "Source version '${SRC_VERSION:-unknown}' does not match installer version $EXPECTED_VERSION; refusing a mismatched pair."

# Identify any existing command before touching anything: a foreign file named
# dns, or a newer dns, is never silently overwritten.
is_managed_binary() {
    [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] || return 1
    head -n 5 "$1" 2>/dev/null | grep -q '^# dns - ' || grep -q '^DNS_VERSION=' "$1" 2>/dev/null
}
version_gt() {
    # True if $1 > $2 for vMAJOR.MINOR.PATCH strings.
    local a="${1#v}" b="${2#v}" i x y
    local -a av=() bv=()
    IFS=. read -ra av <<< "$a"
    IFS=. read -ra bv <<< "$b"
    for i in 0 1 2; do
        x="${av[$i]:-0}"; y="${bv[$i]:-0}"
        case "$x" in *[!0-9]*) x=0 ;; esac
        case "$y" in *[!0-9]*) y=0 ;; esac
        [ "$x" -gt "$y" ] && return 0
        [ "$x" -lt "$y" ] && return 1
    done
    return 1
}
if [ -e "$BIN_FILE" ] || [ -L "$BIN_FILE" ]; then
    if ! is_managed_binary "$BIN_FILE"; then
        [ "$FORCE" -eq 1 ] || fail "Existing $BIN_FILE was not created by dns; refusing to overwrite it (pass --force to replace it)."
    else
        EXISTING_VERSION="$(sed -n 's/^DNS_VERSION="\(.*\)"$/\1/p' "$BIN_FILE" | head -n 1)"
        if [ -n "$EXISTING_VERSION" ] && version_gt "$EXISTING_VERSION" "$EXPECTED_VERSION" && [ "$FORCE" -ne 1 ]; then
            fail "Existing dns $EXISTING_VERSION is newer than $EXPECTED_VERSION; refusing to downgrade (pass --force to downgrade)."
        fi
    fi
fi
if [ "$NO_COMPLETION" -eq 0 ] && [ -f "$COMPLETION_FILE" ] && ! grep -q '_dns_complete' "$COMPLETION_FILE" 2>/dev/null; then
    [ "$FORCE" -eq 1 ] || fail "Existing completion file $COMPLETION_FILE was not created by dns; refusing to overwrite it (pass --force)."
fi
for d in "$BIN_DIR" "$(dirname "$COMPLETION_FILE")" "$(dirname "$MANIFEST_FILE")"; do
    if [ -e "$d" ] && [ ! -d "$d" ]; then
        fail "Install directory path exists and is not a directory: $d"
    fi
done

case "$BIN_FILE" in
    "$HOME"/*) ;;
    *) printf '[WARN] Binary path %s is outside your Home; uninstall will not honor the manifest for it.\n' "$BIN_FILE" >&2 ;;
esac

if [ "$DRY_RUN" -eq 1 ]; then
    printf '[DRY-RUN] Would install dns %s to %s\n' "$EXPECTED_VERSION" "$BIN_FILE"
    [ "$NO_COMPLETION" -eq 0 ] && printf '[DRY-RUN] Would install Bash completion to %s\n' "$COMPLETION_FILE"
    printf '[DRY-RUN] Would write install manifest to %s\n' "$MANIFEST_FILE"
    printf '[DRY-RUN] Personal DNS config path: %s (preserved if present)\n' "$CONFIG_FILE"
    printf '[DRY-RUN] Preview complete. No files were modified.\n'
    exit 0
fi

# --- Transaction: stage everything, verify, rename, roll back on failure. ---
STAGED_BIN=""
STAGED_COMP=""
STAGED_MANIFEST=""
BACKUP_BIN=""
BACKUP_COMP=""
BACKUP_MANIFEST=""
COMMITTED=0
PLACED_BIN=0
PLACED_COMP=0
PLACED_MANIFEST=0

rollback_install() {
    [ "$COMMITTED" -eq 1 ] && return 0
    # Restore backups (or remove newly placed files when there was no backup).
    if [ -n "$BACKUP_BIN" ]; then mv -f "$BACKUP_BIN" "$BIN_FILE" 2>/dev/null || true
    elif [ "$PLACED_BIN" -eq 1 ]; then rm -f "$BIN_FILE" 2>/dev/null || true; fi
    if [ -n "$BACKUP_COMP" ]; then mv -f "$BACKUP_COMP" "$COMPLETION_FILE" 2>/dev/null || true
    elif [ "$PLACED_COMP" -eq 1 ]; then rm -f "$COMPLETION_FILE" 2>/dev/null || true; fi
    if [ -n "$BACKUP_MANIFEST" ]; then mv -f "$BACKUP_MANIFEST" "$MANIFEST_FILE" 2>/dev/null || true
    elif [ "$PLACED_MANIFEST" -eq 1 ]; then rm -f "$MANIFEST_FILE" 2>/dev/null || true; fi
    rm -f "$STAGED_BIN" "$STAGED_COMP" "$STAGED_MANIFEST" 2>/dev/null || true
}
trap 'rollback_install' EXIT
trap 'rollback_install; exit 130' INT TERM HUP

mkdir -p "$BIN_DIR" "$(dirname "$MANIFEST_FILE")" || fail "Could not create install directories."
[ "$NO_COMPLETION" -eq 0 ] && { mkdir -p "$(dirname "$COMPLETION_FILE")" || fail "Could not create completion directory."; }

STAGED_BIN="$(mktemp "${BIN_FILE}.tmp.XXXXXX")" || fail "Could not stage binary in $BIN_DIR."
cat "$SRC_BIN" > "$STAGED_BIN" || fail "Could not stage binary."
chmod 0755 "$STAGED_BIN" || fail "Could not make staged binary executable."
bash -n "$STAGED_BIN" 2>/dev/null || fail "Staged binary fails syntax check."
STAGED_VERSION="$("$STAGED_BIN" --version 2>/dev/null || true)"
[ "$STAGED_VERSION" = "dns $EXPECTED_VERSION" ] || fail "Staged binary reports '${STAGED_VERSION:-nothing}', expected 'dns $EXPECTED_VERSION'."

if [ "$NO_COMPLETION" -eq 0 ]; then
    STAGED_COMP="$(mktemp "${COMPLETION_FILE}.tmp.XXXXXX")" || fail "Could not stage completion file."
    "$STAGED_BIN" completion bash > "$STAGED_COMP" || fail "Could not generate Bash completion from staged binary."
    grep -q '_dns_complete' "$STAGED_COMP" || fail "Generated completion file looks wrong."
    bash -n "$STAGED_COMP" 2>/dev/null || fail "Generated completion file fails syntax check."
    chmod 0644 "$STAGED_COMP" || fail "Could not set completion file mode."
fi

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" 2>/dev/null | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
    fi
}
STAGED_MANIFEST="$(mktemp "${MANIFEST_FILE}.tmp.XXXXXX")" || fail "Could not stage install manifest."
{
    printf 'MANAGED_BY=dnsctl\n'
    printf 'VERSION=%s\n' "$EXPECTED_VERSION"
    printf 'BIN_FILE=%s\n' "$BIN_FILE"
    if [ "$NO_COMPLETION" -eq 0 ]; then
        printf 'COMPLETION_FILE=%s\n' "$COMPLETION_FILE"
    else
        printf 'COMPLETION_FILE=\n'
    fi
    printf 'CONFIG_DIR=%s\n' "$CONFIG_DIR"
    printf 'CONFIG_FILE=%s\n' "$CONFIG_FILE"
    printf 'BIN_SHA256=%s\n' "$(sha256_of "$STAGED_BIN")"
    if [ "$NO_COMPLETION" -eq 0 ]; then
        printf 'COMPLETION_SHA256=%s\n' "$(sha256_of "$STAGED_COMP")"
    fi
} > "$STAGED_MANIFEST" || fail "Could not write install manifest."
chmod 0600 "$STAGED_MANIFEST" || fail "Could not set manifest mode."

# Back up anything being replaced, then rename staged files into place.
if [ -e "$BIN_FILE" ] || [ -L "$BIN_FILE" ]; then
    BACKUP_BIN="$(mktemp "${BIN_FILE}.bak.XXXXXX")" || fail "Could not back up existing binary."
    cat "$BIN_FILE" > "$BACKUP_BIN" 2>/dev/null || fail "Could not back up existing binary."
    chmod 0755 "$BACKUP_BIN" || true
fi
if [ "$NO_COMPLETION" -eq 0 ] && [ -e "$COMPLETION_FILE" ]; then
    BACKUP_COMP="$(mktemp "${COMPLETION_FILE}.bak.XXXXXX")" || fail "Could not back up existing completion file."
    cat "$COMPLETION_FILE" > "$BACKUP_COMP" || fail "Could not back up existing completion file."
fi
if [ -e "$MANIFEST_FILE" ]; then
    BACKUP_MANIFEST="$(mktemp "${MANIFEST_FILE}.bak.XXXXXX")" || fail "Could not back up existing manifest."
    cat "$MANIFEST_FILE" > "$BACKUP_MANIFEST" || fail "Could not back up existing manifest."
fi

mv -f "$STAGED_BIN" "$BIN_FILE" || fail "Could not install binary to $BIN_FILE."
STAGED_BIN=""
PLACED_BIN=1
if [ "$NO_COMPLETION" -eq 0 ]; then
    mv -f "$STAGED_COMP" "$COMPLETION_FILE" || fail "Could not install completion file; rolling back."
    STAGED_COMP=""
    PLACED_COMP=1
fi
mv -f "$STAGED_MANIFEST" "$MANIFEST_FILE" || fail "Could not install manifest; rolling back."
STAGED_MANIFEST=""
PLACED_MANIFEST=1

# Post-install verification before committing (dropping backups).
INSTALLED_VERSION="$("$BIN_FILE" --version 2>/dev/null || true)"
[ "$INSTALLED_VERSION" = "dns $EXPECTED_VERSION" ] || fail "Installed binary verification failed; rolling back."
if [ "$NO_COMPLETION" -eq 0 ]; then
    grep -q '_dns_complete' "$COMPLETION_FILE" || fail "Installed completion verification failed; rolling back."
fi

COMMITTED=1
trap - EXIT INT TERM HUP
rm -f "$BACKUP_BIN" "$BACKUP_COMP" "$BACKUP_MANIFEST" 2>/dev/null || true

printf '[OK] Installed %s\n' "$BIN_FILE"
[ "$NO_COMPLETION" -eq 0 ] && printf '[OK] Installed Bash completion %s\n' "$COMPLETION_FILE"
printf '[OK] Wrote install manifest %s\n' "$MANIFEST_FILE"
printf '[INFO] No shell startup files or system DNS settings were modified.\n'
printf '[INFO] Personal DNS config path: %s (created when you run '\''dns set <ip>'\'').\n' "$CONFIG_FILE"

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) printf '[WARN] %s is not in your PATH. Add: export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR" ;;
esac

printf '[INFO] Next steps: dns set <ip> [ip...]  &&  dns on\n'
