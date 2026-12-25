#!/usr/bin/env bash
# Self-contained, verified uninstaller for dns (and legacy dnsctl artifacts).
# Never relies on the installed dns binary being present or functional.
set -euo pipefail

DRY_RUN=0
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help)
            printf 'Usage: uninstall [--dry-run] [-h|--help]\n'
            printf 'Revert all active DNS overrides (new and legacy), remove all app files,\n'
            printf 'and verify that no changes remain.\n'
            exit 0 ;;
        *)
            printf 'Error: Unknown option: %s (Usage: uninstall [--dry-run] [-h|--help])\n' "$1" >&2
            exit 1 ;;
    esac
done

ROOT="${DNS_ROOT:-}"
PATH="$PATH:${ROOT}/usr/sbin:${ROOT}/sbin"
export PATH

resolve_invoker_home() {
    local fallback="${HOME:-}"
    if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
        local entry="" home_dir=""
        if command -v getent >/dev/null 2>&1; then
            entry="$(getent passwd "$SUDO_USER" 2>/dev/null || true)"
        fi
        home_dir="$(printf '%s' "$entry" | cut -d: -f6)"
        if [ -n "$home_dir" ] && [[ "$home_dir" == /* ]] && [ -d "$home_dir" ]; then
            printf '%s' "$home_dir"
            return 0
        fi
    fi
    printf '%s' "$fallback"
}

INVOKER_HOME="$(resolve_invoker_home)"
BIN_DIR="${DNS_BIN_DIR:-${INVOKER_HOME}/.local/bin}"
CONFIG_DIR="${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-${INVOKER_HOME}/.config}/dns}"

REMOVED_COUNT=0
REMAINING=()
MANUAL_HINTS=()
NM_RELOAD_NEEDED=0
NM_RELOAD_FAILED=0

log_ok()   { printf '[OK] %s\n' "$1"; }
log_skip() { printf '[SKIP] %s\n' "$1"; }
log_warn() { printf '[WARN] %s\n' "$1"; }
log_fail() { printf '[FAIL] %s\n' "$1"; }
log_dry()  { printf '[DRY-RUN] %s\n' "$1"; }

add_remaining() {
    local item="$1" hint="$2"
    REMAINING+=("$item")
    if [ -n "$hint" ]; then
        MANUAL_HINTS+=("$hint")
    fi
}

trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    printf '%s' "${s%"${s##*[![:space:]]}"}"
}

read_kv() {
    local file="$1" key="$2" line
    [ -r "$file" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        line="$(trim "$line")"
        if [[ "$line" == "${key}="* ]]; then
            printf '%s' "${line#*=}"
            return 0
        fi
    done < "$file"
    return 1
}

run_priv() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo -- "$@"
    else
        return 127
    fi
}

path_present() {
    [ -e "$1" ] || [ -L "$1" ]
}

remove_path() {
    local target="$1" hint="$2" dir
    path_present "$target" || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        log_dry "Would remove $target"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
        return 0
    fi
    dir="$(dirname "$target")"
    if [ -w "$dir" ] || [ "$(id -u)" -eq 0 ]; then
        if rm -f "$target" 2>/dev/null && ! path_present "$target"; then
            log_ok "Removed $target"
            REMOVED_COUNT=$((REMOVED_COUNT + 1))
            return 0
        fi
    fi
    if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
        if sudo -- rm -f "$target" >/dev/null 2>&1 && ! path_present "$target"; then
            log_ok "Removed $target"
            REMOVED_COUNT=$((REMOVED_COUNT + 1))
            return 0
        fi
    fi
    log_fail "Could not remove $target"
    add_remaining "$target" "${hint:-sudo rm -f \"$target\"}"
    return 1
}

is_openresolv_available() {
    command -v resolvconf >/dev/null 2>&1 || return 1
    local rc_real
    rc_real="$(readlink -f "$(command -v resolvconf)" 2>/dev/null || command -v resolvconf)"
    [[ "$rc_real" != *resolvectl* ]] || return 1
    grep -q 'openresolv' "$rc_real" 2>/dev/null || [ -e "${ROOT}/etc/resolvconf.conf" ]
}

openresolv_iface_active() {
    local iface="$1"
    [ -n "$(resolvconf -l "$iface" 2>/dev/null || true)" ] || path_present "${ROOT}/run/resolvconf/interfaces/${iface}"
}

revert_openresolv_iface() {
    local iface="$1"
    is_openresolv_available || return 0
    openresolv_iface_active "$iface" || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        log_dry "Would revert openresolv interface '$iface' (resolvconf -d $iface)"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
        return 0
    fi
    if run_priv resolvconf -d "$iface" >/dev/null 2>&1 && ! openresolv_iface_active "$iface"; then
        log_ok "Reverted openresolv interface '$iface'"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
    else
        log_fail "Failed to revert openresolv interface '$iface'"
        add_remaining "openresolv interface '$iface'" "sudo resolvconf -d $iface"
    fi
}

revert_resolved_state() {
    local state_file="$1" iface=""
    path_present "$state_file" || return 0
    iface="$(read_kv "$state_file" "INTERFACE" || true)"
    if [ "$DRY_RUN" -eq 1 ]; then
        if [ -n "$iface" ]; then
            log_dry "Would revert systemd-resolved interface '$iface' (resolvectl revert $iface)"
        else
            log_dry "Would remove unreadable systemd-resolved state file $state_file"
        fi
        log_dry "Would remove $state_file"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
        return 0
    fi
    if [ -n "$iface" ] && command -v resolvectl >/dev/null 2>&1; then
        if run_priv resolvectl revert "$iface" >/dev/null 2>&1; then
            log_ok "Reverted systemd-resolved interface '$iface'"
            REMOVED_COUNT=$((REMOVED_COUNT + 1))
            remove_path "$state_file" "sudo rm -f \"$state_file\"" || true
        else
            log_fail "Failed to revert systemd-resolved interface '$iface'"
            add_remaining "systemd-resolved interface '$iface' (state: $state_file)" "sudo resolvectl revert $iface && sudo rm -f \"$state_file\""
        fi
    elif [ -n "$iface" ]; then
        log_fail "resolvectl not found; cannot revert systemd-resolved interface '$iface'"
        add_remaining "systemd-resolved interface '$iface' (state: $state_file)" "sudo resolvectl revert $iface && sudo rm -f \"$state_file\""
    else
        log_warn "No INTERFACE recorded in $state_file; removing stale state file"
        remove_path "$state_file" "sudo rm -f \"$state_file\"" || true
    fi
}

shopt -s nullglob

# 1. openresolv overrides (new + legacy)
revert_openresolv_iface "dns"
revert_openresolv_iface "dnsctl"

# 2. NetworkManager drop-ins (new + legacy + atomic temp leftovers)
nm_dir="${ROOT}/etc/NetworkManager/conf.d"
for f in "$nm_dir/99-dns.conf" "$nm_dir/99-dnsctl.conf" "$nm_dir"/99-dns.conf.?????? "$nm_dir"/99-dnsctl.conf.??????; do
    if path_present "$f"; then
        if [ "$f" = "$nm_dir/99-dns.conf" ] || [ "$f" = "$nm_dir/99-dnsctl.conf" ]; then
            NM_RELOAD_NEEDED=1
        fi
        remove_path "$f" "sudo rm -f \"$f\"" || true
    fi
done
if [ "$NM_RELOAD_NEEDED" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        log_dry "Would reload NetworkManager configuration (nmcli general reload conf)"
    elif command -v nmcli >/dev/null 2>&1 && [ "$(nmcli -t -f RUNNING general 2>/dev/null || true)" = "running" ]; then
        if run_priv nmcli general reload conf >/dev/null 2>&1; then
            log_ok "Reloaded NetworkManager configuration"
        else
            NM_RELOAD_FAILED=1
            log_fail "Failed to reload NetworkManager configuration"
            add_remaining "NetworkManager active reload" "sudo nmcli general reload conf"
        fi
    else
        log_warn "NetworkManager is not running; drop-in removed but live reload skipped"
    fi
fi

# 3. systemd-resolved state (new + legacy + atomic temp leftovers)
revert_resolved_state "${ROOT}/run/dns.resolved.state"
revert_resolved_state "${ROOT}/run/dnsctl.resolved.state"
for f in "${ROOT}/run"/dns.resolved.state.?????? "${ROOT}/run"/dnsctl.resolved.state.??????; do
    remove_path "$f" "sudo rm -f \"$f\"" || true
done

# 4. Transient locks and legacy global config (plus atomic temp leftovers)
for f in "${ROOT}/run/dns.lock" "${ROOT}/run/dnsctl.lock" "${ROOT}/etc/dnsctl.conf" "${ROOT}/etc"/dnsctl.conf.??????; do
    remove_path "$f" "sudo rm -f \"$f\"" || true
done

# 5. User binaries and legacy shortcuts
for name in dns dnsctl dns-on dns-off dns-set dns-status; do
    remove_path "$BIN_DIR/$name" "rm -f \"$BIN_DIR/$name\"" || true
done

# 6. User Home config and atomic temp leftovers; rmdir only if empty
remove_path "$CONFIG_DIR/config" "rm -f \"$CONFIG_DIR/config\"" || true
for f in "$CONFIG_DIR"/config.??????; do
    remove_path "$f" "rm -f \"$f\"" || true
done
if [ -d "$CONFIG_DIR" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        if [ -z "$(ls -A "$CONFIG_DIR" 2>/dev/null || true)" ]; then
            log_dry "Would remove empty directory $CONFIG_DIR"
        else
            log_dry "Would keep non-empty directory $CONFIG_DIR (contains unrelated files)"
        fi
    elif rmdir "$CONFIG_DIR" 2>/dev/null; then
        log_ok "Removed empty directory $CONFIG_DIR"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
    elif [ -n "$(ls -A "$CONFIG_DIR" 2>/dev/null || true)" ]; then
        log_skip "Kept non-empty directory $CONFIG_DIR (contains unrelated files)"
    else
        log_fail "Could not remove empty directory $CONFIG_DIR"
        add_remaining "$CONFIG_DIR" "rmdir \"$CONFIG_DIR\""
    fi
fi

shopt -u nullglob

if [ "$DRY_RUN" -eq 1 ]; then
    if [ "$REMOVED_COUNT" -eq 0 ]; then
        log_skip "Nothing to remove; system is already clean."
    else
        printf '[DRY-RUN] Preview complete. No files or DNS settings were modified.\n'
    fi
    exit 0
fi

# Post-uninstall verification pass
verify_absent() {
    local target="$1" hint="$2" seen=0 item
    if path_present "$target"; then
        if [ "${#REMAINING[@]}" -gt 0 ]; then
            for item in "${REMAINING[@]}"; do
                [ "$item" = "$target" ] && seen=1
            done
        fi
        if [ "$seen" -eq 0 ]; then
            add_remaining "$target" "$hint"
        fi
    fi
}

shopt -s nullglob
if is_openresolv_available; then
    for iface in dns dnsctl; do
        if openresolv_iface_active "$iface"; then
            seen=0
            if [ "${#REMAINING[@]}" -gt 0 ]; then
                for item in "${REMAINING[@]}"; do
                    [ "$item" = "openresolv interface '$iface'" ] && seen=1
                done
            fi
            [ "$seen" -eq 0 ] && add_remaining "openresolv interface '$iface'" "sudo resolvconf -d $iface"
        fi
    done
fi
for f in "$nm_dir/99-dns.conf" "$nm_dir/99-dnsctl.conf" "$nm_dir"/99-dns.conf.?????? "$nm_dir"/99-dnsctl.conf.?????? \
         "${ROOT}/run/dns.resolved.state" "${ROOT}/run/dnsctl.resolved.state" \
         "${ROOT}/run"/dns.resolved.state.?????? "${ROOT}/run"/dnsctl.resolved.state.?????? \
         "${ROOT}/run/dns.lock" "${ROOT}/run/dnsctl.lock" \
         "${ROOT}/etc/dnsctl.conf" "${ROOT}/etc"/dnsctl.conf.??????; do
    verify_absent "$f" "sudo rm -f \"$f\""
done
for name in dns dnsctl dns-on dns-off dns-set dns-status; do
    verify_absent "$BIN_DIR/$name" "rm -f \"$BIN_DIR/$name\""
done
verify_absent "$CONFIG_DIR/config" "rm -f \"$CONFIG_DIR/config\""
for f in "$CONFIG_DIR"/config.??????; do
    verify_absent "$f" "rm -f \"$f\""
done
shopt -u nullglob

if [ "${#REMAINING[@]}" -gt 0 ] || [ "$NM_RELOAD_FAILED" -ne 0 ]; then
    log_fail "Uninstall incomplete. The following items could not be fully reverted or removed:"
    for item in "${REMAINING[@]}"; do
        printf '  - %s\n' "$item" >&2
    done
    if [ "${#MANUAL_HINTS[@]}" -gt 0 ]; then
        printf '[INFO] Manual recovery commands:\n' >&2
        for hint in "${MANUAL_HINTS[@]}"; do
            printf '  %s\n' "$hint" >&2
        done
    fi
    exit 1
fi

if [ "$REMOVED_COUNT" -eq 0 ]; then
    log_skip "Nothing to remove; system is already clean."
else
    log_ok "Verified: all DNS overrides restored and all dns files removed."
fi
