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

log_ok()   { printf '[OK] %s\n' "$1"; }
log_skip() { printf '[SKIP] %s\n' "$1"; }
log_warn() { printf '[WARN] %s\n' "$1"; }
log_fail() { printf '[FAIL] %s\n' "$1" >&2; }
log_dry()  { printf '[DRY-RUN] %s\n' "$1"; }

# BEGIN GENERATED: legacy-artifacts
CURRENT_CLI_NAME="dns"
LEGACY_CLI_NAMES=(dnsctl dns-on dns-off dns-set dns-status)
RESOLVCONF_IFACE="dns"
LEGACY_RESOLVCONF_IFACE="dnsctl"
NM_DROPIN_NAME="99-dns.conf"
LEGACY_NM_DROPIN_NAME="99-dnsctl.conf"
RESOLVED_STATE_NAME="dns.resolved.state"
LEGACY_RESOLVED_STATE_NAME="dnsctl.resolved.state"
LOCK_NAME="dns.lock"
LEGACY_LOCK_NAME="dnsctl.lock"
LEGACY_CONF_NAME="dnsctl.conf"
# END GENERATED: legacy-artifacts

# BEGIN GENERATED: shared-uninstall
shared_trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    printf '%s' "${s%"${s##*[![:space:]]}"}"
}

shared_read_kv() {
    local file="$1" key="$2" line
    [ -r "$file" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        line="$(shared_trim "$line")"
        if [[ "$line" == "${key}="* ]]; then
            printf '%s' "${line#*=}"
            return 0
        fi
    done < "$file"
    return 1
}

shared_path_present() {
    [ -e "$1" ] || [ -L "$1" ]
}

shared_run_priv() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo -- "$@"
    else
        return 127
    fi
}

# Resolve invoking user's Home, UID, and GID safely even after sudo resets HOME to /root.
# Sets INVOKER_HOME, INVOKER_UID, INVOKER_GID.
resolve_invoker_home() {
    INVOKER_HOME="${HOME:-}"
    INVOKER_UID=""
    INVOKER_GID=""
    if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
        local entry="" home_dir="" uid="" gid=""
        if command -v getent >/dev/null 2>&1; then
            entry="$(getent passwd "$SUDO_USER" 2>/dev/null || true)"
        fi
        IFS=: read -r _ _ uid gid _ home_dir _ <<< "$entry"
        if [ -n "$home_dir" ] && [[ "$home_dir" == /* ]] && [ -d "$home_dir" ]; then
            INVOKER_HOME="$home_dir"
            INVOKER_UID="$uid"
            INVOKER_GID="$gid"
        fi
    fi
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
    [ -n "$(resolvconf -l "$iface" 2>/dev/null || true)" ] || shared_path_present "${ROOT}/run/resolvconf/interfaces/${iface}"
}

run_uninstall() {
    local dry_run="${1:-0}"
    local nm_dir="${ROOT}/etc/NetworkManager/conf.d"
    local nm_dropin="${nm_dir}/${NM_DROPIN_NAME}"
    local legacy_nm_dropin="${nm_dir}/${LEGACY_NM_DROPIN_NAME}"
    local resolved_state="${ROOT}/run/${RESOLVED_STATE_NAME}"
    local legacy_resolved_state="${ROOT}/run/${LEGACY_RESOLVED_STATE_NAME}"
    local lock_file="${ROOT}/run/${LOCK_NAME}"
    local legacy_lock_file="${ROOT}/run/${LEGACY_LOCK_NAME}"
    local legacy_conf_file="${ROOT}/etc/${LEGACY_CONF_NAME}"
    local cfg_file="${CONFIG_FILE:-${CONFIG_DIR}/config}"

    local removed_count=0 nm_reload_needed=0 nm_reload_failed=0
    local -a remaining=() manual_hints=()

    _u_add_remaining() {
        remaining+=("$1")
        [ -n "${2:-}" ] && manual_hints+=("$2")
    }

    _u_rm_target() {
        local target="$1" hint="$2" dir
        shared_path_present "$target" || return 0
        if [ "$dry_run" -eq 1 ]; then
            log_dry "Would remove $target"
            removed_count=$((removed_count + 1))
            return 0
        fi
        dir="$(dirname "$target")"
        if [ -w "$dir" ] || [ "$(id -u)" -eq 0 ]; then
            if rm -f "$target" 2>/dev/null && ! shared_path_present "$target"; then
                log_ok "Removed $target"
                removed_count=$((removed_count + 1))
                return 0
            fi
        fi
        if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
            if sudo -- rm -f "$target" >/dev/null 2>&1 && ! shared_path_present "$target"; then
                log_ok "Removed $target"
                removed_count=$((removed_count + 1))
                return 0
            fi
        fi
        log_fail "Could not remove $target"
        _u_add_remaining "$target" "${hint:-sudo rm -f \"$target\"}"
    }

    _u_verify_absent() {
        local target="$1" hint="$2" seen=0 item
        if shared_path_present "$target"; then
            if [ "${#remaining[@]}" -gt 0 ]; then
                for item in "${remaining[@]}"; do
                    [ "$item" = "$target" ] && seen=1
                done
            fi
            [ "$seen" -eq 0 ] && _u_add_remaining "$target" "$hint"
        fi
    }

    shopt -s nullglob

    # 1. openresolv overrides (new + legacy)
    local iface
    if is_openresolv_available; then
        for iface in "$RESOLVCONF_IFACE" "$LEGACY_RESOLVCONF_IFACE"; do
            if openresolv_iface_active "$iface"; then
                if [ "$dry_run" -eq 1 ]; then
                    log_dry "Would revert openresolv interface '$iface' (resolvconf -d $iface)"
                    removed_count=$((removed_count + 1))
                elif shared_run_priv resolvconf -d "$iface" >/dev/null 2>&1 && ! openresolv_iface_active "$iface"; then
                    log_ok "Reverted openresolv interface '$iface'"
                    removed_count=$((removed_count + 1))
                else
                    log_fail "Failed to revert openresolv interface '$iface'"
                    _u_add_remaining "openresolv interface '$iface'" "sudo resolvconf -d $iface"
                fi
            fi
        done
    fi

    # 2. NetworkManager drop-ins (new + legacy + atomic temp leftovers)
    local f
    for f in "$nm_dropin" "$legacy_nm_dropin" "$nm_dir"/"${NM_DROPIN_NAME}".?????? "$nm_dir"/"${LEGACY_NM_DROPIN_NAME}".??????; do
        if shared_path_present "$f"; then
            if [ "$f" = "$nm_dropin" ] || [ "$f" = "$legacy_nm_dropin" ]; then
                nm_reload_needed=1
            fi
            _u_rm_target "$f" "sudo rm -f \"$f\""
        fi
    done
    if [ "$nm_reload_needed" -eq 1 ]; then
        if [ "$dry_run" -eq 1 ]; then
            log_dry "Would reload NetworkManager configuration (nmcli general reload conf)"
        elif command -v nmcli >/dev/null 2>&1 && [ "$(nmcli -t -f RUNNING general 2>/dev/null || true)" = "running" ]; then
            if shared_run_priv nmcli general reload conf >/dev/null 2>&1; then
                log_ok "Reloaded NetworkManager configuration"
            else
                nm_reload_failed=1
                log_fail "Failed to reload NetworkManager configuration"
                _u_add_remaining "NetworkManager active reload" "sudo nmcli general reload conf"
            fi
        else
            log_warn "NetworkManager is not running; drop-in removed but live reload skipped"
        fi
    fi

    # 3. systemd-resolved state (new + legacy + atomic temp leftovers)
    local sfile
    for sfile in "$resolved_state" "$legacy_resolved_state"; do
        shared_path_present "$sfile" || continue
        iface="$(shared_read_kv "$sfile" "INTERFACE" || true)"
        if [ "$dry_run" -eq 1 ]; then
            if [ -n "$iface" ]; then
                log_dry "Would revert systemd-resolved interface '$iface' (resolvectl revert $iface)"
            else
                log_dry "Would remove unreadable systemd-resolved state file $sfile"
            fi
            log_dry "Would remove $sfile"
            removed_count=$((removed_count + 1))
        elif [ -n "$iface" ] && command -v resolvectl >/dev/null 2>&1; then
            if shared_run_priv resolvectl revert "$iface" >/dev/null 2>&1; then
                log_ok "Reverted systemd-resolved interface '$iface'"
                removed_count=$((removed_count + 1))
                _u_rm_target "$sfile" "sudo rm -f \"$sfile\""
            else
                log_fail "Failed to revert systemd-resolved interface '$iface'"
                _u_add_remaining "systemd-resolved interface '$iface' (state: $sfile)" "sudo resolvectl revert $iface && sudo rm -f \"$sfile\""
            fi
        elif [ -n "$iface" ]; then
            log_fail "resolvectl not found; cannot revert systemd-resolved interface '$iface'"
            _u_add_remaining "systemd-resolved interface '$iface' (state: $sfile)" "sudo resolvectl revert $iface && sudo rm -f \"$sfile\""
        else
            log_warn "No INTERFACE recorded in $sfile; removing stale state file"
            _u_rm_target "$sfile" "sudo rm -f \"$sfile\""
        fi
    done
    for f in "${ROOT}/run"/"${RESOLVED_STATE_NAME}".?????? "${ROOT}/run"/"${LEGACY_RESOLVED_STATE_NAME}".??????; do
        _u_rm_target "$f" "sudo rm -f \"$f\""
    done

    # 4. Transient locks and legacy global config (plus atomic temp leftovers)
    for f in "$lock_file" "$legacy_lock_file" "$legacy_conf_file" "${ROOT}/etc"/"${LEGACY_CONF_NAME}".??????; do
        _u_rm_target "$f" "sudo rm -f \"$f\""
    done

    # 5. User binaries and legacy shortcuts
    local name
    for name in "$CURRENT_CLI_NAME" "${LEGACY_CLI_NAMES[@]}"; do
        _u_rm_target "$BIN_DIR/$name" "rm -f \"$BIN_DIR/$name\""
    done

    # 6. User Home config and atomic temp leftovers; rmdir only if empty
    _u_rm_target "$cfg_file" "rm -f \"$cfg_file\""
    for f in "$CONFIG_DIR"/config.??????; do
        _u_rm_target "$f" "rm -f \"$f\""
    done
    if [ -d "$CONFIG_DIR" ]; then
        if [ "$dry_run" -eq 1 ]; then
            if [ -z "$(ls -A "$CONFIG_DIR" 2>/dev/null || true)" ]; then
                log_dry "Would remove empty directory $CONFIG_DIR"
            else
                log_dry "Would keep non-empty directory $CONFIG_DIR (contains unrelated files)"
            fi
        elif rmdir "$CONFIG_DIR" 2>/dev/null; then
            log_ok "Removed empty directory $CONFIG_DIR"
            removed_count=$((removed_count + 1))
        elif [ -n "$(ls -A "$CONFIG_DIR" 2>/dev/null || true)" ]; then
            log_skip "Kept non-empty directory $CONFIG_DIR (contains unrelated files)"
        else
            log_fail "Could not remove empty directory $CONFIG_DIR"
            _u_add_remaining "$CONFIG_DIR" "rmdir \"$CONFIG_DIR\""
        fi
    fi

    shopt -u nullglob

    if [ "$dry_run" -eq 1 ]; then
        if [ "$removed_count" -eq 0 ]; then
            log_skip "Nothing to remove; system is already clean."
        else
            printf '[DRY-RUN] Preview complete. No files or DNS settings were modified.\n'
        fi
        return 0
    fi

    # Post-uninstall verification pass
    shopt -s nullglob
    if is_openresolv_available; then
        for iface in "$RESOLVCONF_IFACE" "$LEGACY_RESOLVCONF_IFACE"; do
            if openresolv_iface_active "$iface"; then
                local seen=0 item
                if [ "${#remaining[@]}" -gt 0 ]; then
                    for item in "${remaining[@]}"; do
                        [ "$item" = "openresolv interface '$iface'" ] && seen=1
                    done
                fi
                [ "$seen" -eq 0 ] && _u_add_remaining "openresolv interface '$iface'" "sudo resolvconf -d $iface"
            fi
        done
    fi
    for f in "$nm_dropin" "$legacy_nm_dropin" "$nm_dir"/"${NM_DROPIN_NAME}".?????? "$nm_dir"/"${LEGACY_NM_DROPIN_NAME}".?????? \
             "$resolved_state" "$legacy_resolved_state" \
             "${ROOT}/run"/"${RESOLVED_STATE_NAME}".?????? "${ROOT}/run"/"${LEGACY_RESOLVED_STATE_NAME}".?????? \
             "$lock_file" "$legacy_lock_file" "$legacy_conf_file" "${ROOT}/etc"/"${LEGACY_CONF_NAME}".??????; do
        _u_verify_absent "$f" "sudo rm -f \"$f\""
    done
    for name in "$CURRENT_CLI_NAME" "${LEGACY_CLI_NAMES[@]}"; do
        _u_verify_absent "$BIN_DIR/$name" "rm -f \"$BIN_DIR/$name\""
    done
    _u_verify_absent "$cfg_file" "rm -f \"$cfg_file\""
    for f in "$CONFIG_DIR"/config.??????; do
        _u_verify_absent "$f" "rm -f \"$f\""
    done
    shopt -u nullglob

    if [ "${#remaining[@]}" -gt 0 ] || [ "$nm_reload_failed" -ne 0 ]; then
        log_fail "Uninstall incomplete. The following items could not be fully reverted or removed:"
        local item hint
        for item in "${remaining[@]}"; do
            printf '  - %s\n' "$item" >&2
        done
        if [ "${#manual_hints[@]}" -gt 0 ]; then
            printf '[INFO] Manual recovery commands:\n' >&2
            for hint in "${manual_hints[@]}"; do
                printf '  %s\n' "$hint" >&2
            done
        fi
        return 1
    fi

    if [ "$removed_count" -eq 0 ]; then
        log_skip "Nothing to remove; system is already clean."
    else
        log_ok "Verified: all DNS overrides restored and all dns files removed."
    fi
}
# END GENERATED: shared-uninstall

resolve_invoker_home
BIN_DIR="${DNS_BIN_DIR:-${INVOKER_HOME}/.local/bin}"
CONFIG_DIR="${DNS_CONFIG_DIR:-${XDG_CONFIG_HOME:-${INVOKER_HOME}/.config}/dns}"
CONFIG_FILE="${CONFIG_DIR}/config"

run_uninstall "$DRY_RUN"
