#!/usr/bin/env bash
# Isolated mock-root test suite for dns (never touches host system files).
set -euo pipefail

REPO_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT_REPO_DIR="$(CDPATH="" cd "$REPO_DIR/.." && pwd)"
DNS_BIN="$REPO_DIR/bin/dns"
INSTALL_ROOT="$ROOT_REPO_DIR/install"
UNINSTALL_ROOT="$ROOT_REPO_DIR/uninstall"
INSTALL_SH="$REPO_DIR/install.sh"
UNINSTALL_SH="$REPO_DIR/uninstall.sh"

PASS=0
FAIL=0

TMP_BASE="$(mktemp -d)"
cleanup_all() {
    chmod -R u+rwX "$TMP_BASE" 2>/dev/null || true
    rm -rf "$TMP_BASE"
}
trap cleanup_all EXIT

fail_msg() { printf 'FAIL: %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }
pass_msg() { printf 'PASS: %s\n' "$1"; PASS=$((PASS + 1)); }

assert_eq() {
    local got="$1" want="$2" label="$3"
    if [ "$got" = "$want" ]; then pass_msg "$label"; else fail_msg "$label (got '$got', want '$want')"; fi
}

assert_contains() {
    local hay="$1" needle="$2" label="$3"
    if [[ "$hay" == *"$needle"* ]]; then pass_msg "$label"; else fail_msg "$label (missing '$needle' in '$hay')"; fi
}

assert_not_contains() {
    local hay="$1" needle="$2" label="$3"
    if [[ "$hay" != *"$needle"* ]]; then pass_msg "$label"; else fail_msg "$label (unexpected '$needle' in '$hay')"; fi
}

assert_absent() {
    local target="$1" label="$2"
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then pass_msg "$label"; else fail_msg "$label (still exists: $target)"; fi
}

assert_exists() {
    local target="$1" label="$2"
    if [ -e "$target" ] || [ -L "$target" ]; then pass_msg "$label"; else fail_msg "$label (missing: $target)"; fi
}

setup_env() {
    local name="$1"
    local backend="${2:-all}"
    local tdir="$TMP_BASE/$name"
    rm -rf "$tdir"
    mkdir -p "$tdir/root/etc/NetworkManager/conf.d" "$tdir/root/run/NetworkManager/conf.d" "$tdir/root/run/resolvconf/interfaces" "$tdir/bin" "$tdir/home" "$tdir/localbin" "$tdir/log"
    printf 'nameserver 192.168.1.1\n' > "$tdir/root/etc/resolv.conf"

    cat > "$tdir/bin/id" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "-u" ]; then
    echo "${MOCK_UID:-0}"
    exit 0
fi
exec /usr/bin/id "$@"
EOF
    chmod +x "$tdir/bin/id"

    if [ "$backend" = "all" ] || [ "$backend" = "openresolv" ]; then
        touch "$tdir/root/etc/resolvconf.conf"
        cat > "$tdir/bin/resolvconf" <<'EOF'
#!/usr/bin/env bash
# openresolv mock
set -euo pipefail
IFACE_DIR="${DNS_ROOT}/run/resolvconf/interfaces"
mkdir -p "$IFACE_DIR"
[ -n "${MOCK_LOG:-}" ] && printf 'resolvconf %s\n' "$*" >> "$MOCK_LOG"
[ "${MOCK_RC_FAIL:-0}" = "1" ] && exit 1
while [ $# -gt 0 ]; do
    case "$1" in
        -a)
            cat > "$IFACE_DIR/$2"
            { cat "$IFACE_DIR/$2"; printf 'nameserver 192.168.1.1\n'; } > "${DNS_ROOT}/etc/resolv.conf"
            exit 0 ;;
        -d)
            rm -f "$IFACE_DIR/$2"
            printf 'nameserver 192.168.1.1\n' > "${DNS_ROOT}/etc/resolv.conf"
            exit 0 ;;
        -l)
            [ -f "$IFACE_DIR/$2" ] && cat "$IFACE_DIR/$2"
            exit 0 ;;
        *) shift ;;
    esac
done
EOF
        chmod +x "$tdir/bin/resolvconf"
    fi

    if [ "$backend" = "all" ] || [ "$backend" = "NetworkManager" ]; then
        cat > "$tdir/bin/nmcli" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = "-t" ] && [ "${2:-}" = "-f" ] && [ "${3:-}" = "RUNNING" ]; then
    echo "${MOCK_NM_STATE:-running}"
    exit 0
fi
[ -n "${MOCK_LOG:-}" ] && printf 'nmcli %s\n' "$*" >> "$MOCK_LOG"
[ "${MOCK_NM_FAIL:-0}" = "1" ] && exit 1
if [ "${1:-}" = "general" ] && [ "${2:-}" = "reload" ]; then
    DROPIN="${DNS_ROOT}/run/NetworkManager/conf.d/99-dnsctl.conf"
        [ -f "$DROPIN" ] || DROPIN="${DNS_ROOT}/run/NetworkManager/conf.d/99-dns.conf"
    if [ -f "$DROPIN" ]; then
        srvs="$(sed -n 's/^servers=//p' "$DROPIN" | tr ',' ' ')"
        { for s in $srvs; do printf 'nameserver %s\n' "$s"; done; } > "${DNS_ROOT}/etc/resolv.conf"
    else
        printf 'nameserver 192.168.1.1\n' > "${DNS_ROOT}/etc/resolv.conf"
    fi
fi
EOF
        chmod +x "$tdir/bin/nmcli"
    fi

    if [ "$backend" = "all" ] || [ "$backend" = "systemd-resolved" ]; then
        cat > "$tdir/bin/resolvectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = "status" ]; then
    [ "${MOCK_RESOLVED_UP:-1}" = "1" ] && exit 0 || exit 1
fi
[ -n "${MOCK_LOG:-}" ] && printf 'resolvectl %s\n' "$*" >> "$MOCK_LOG"
[ "${MOCK_RESOLVED_FAIL:-0}" = "1" ] && exit 1
case "${1:-}" in
    dns)
        if [ $# -eq 1 ]; then
            printf 'Global: %s\n' "${MOCK_RESOLVED_UPSTREAM:-}"
            printf 'Link 2 (%s): %s\n' "${MOCK_IFACE:-eth0}" "${MOCK_PREV_DNS:-192.168.1.1}"
        elif [ $# -eq 2 ]; then
            printf 'Link 2 (%s): %s\n' "$2" "${MOCK_PREV_DNS:-192.168.1.1}"
        else
            shift; iface="$1"; shift
            { for s in "$@"; do printf 'nameserver %s\n' "$s"; done; } > "${DNS_ROOT}/etc/resolv.conf"
        fi ;;
    domain)
        if [ $# -eq 2 ]; then
            printf 'Link 2 (%s): %s\n' "$2" "${MOCK_PREV_DOMAINS:-corp.local}"
        fi ;;
    default-route)
        if [ $# -eq 2 ]; then
            printf 'Link 2 (%s): %s\n' "$2" "${MOCK_PREV_DR:-no}"
        fi ;;
    revert)
        printf 'nameserver 192.168.1.1\n' > "${DNS_ROOT}/etc/resolv.conf" ;;
    query)
        [ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 1 || exit 0 ;;
esac
EOF
        chmod +x "$tdir/bin/resolvectl"
    fi

    cat > "$tdir/bin/ip" <<'EOF'
#!/usr/bin/env bash
printf 'default via 192.168.1.1 dev %s\n' "${MOCK_IFACE:-eth0}"
EOF
    chmod +x "$tdir/bin/ip"

    cat > "$tdir/bin/getent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = "passwd" ]; then
    if [ -n "${MOCK_PASSWD_LINE:-}" ]; then
        printf '%s\n' "$MOCK_PASSWD_LINE"
        exit 0
    fi
    exec /usr/bin/getent "$@"
fi
[ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 2
if [ -n "${MOCK_LOOKUP_SUCCEED_ON:-}" ]; then
    cnt_file="${DNS_ROOT}/state_lookup_count"
    c=0
    [ -f "$cnt_file" ] && c="$(cat "$cnt_file")"
    c=$((c + 1))
    echo "$c" > "$cnt_file"
    [ "$c" -ge "$MOCK_LOOKUP_SUCCEED_ON" ] && exit 0 || exit 2
fi
echo "93.184.216.34 ${2:-example.com}"
EOF
    chmod +x "$tdir/bin/getent"

    cat > "$tdir/bin/dig" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ -n "${MOCK_DIG_LOG:-}" ] && printf '%s\n' "$*" >> "$MOCK_DIG_LOG"
[ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 9
if [ -n "${MOCK_LOOKUP_SUCCEED_ON:-}" ]; then
    cnt_file="${DNS_ROOT}/state_lookup_count"
    c=0
    [ -f "$cnt_file" ] && c="$(cat "$cnt_file")"
    c=$((c + 1))
    echo "$c" > "$cnt_file"
    [ "$c" -ge "$MOCK_LOOKUP_SUCCEED_ON" ] && { printf ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1\n;; ANSWER: 1\nexample.com. 300 IN A 93.184.216.34\n'; exit 0; } || exit 9
fi
printf ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1\n;; ANSWER: 1\nexample.com. 300 IN A 93.184.216.34\n'
exit 0
EOF
    chmod +x "$tdir/bin/dig"

    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    cat > "$tdir/bin/chown" <<'EOF'
#!/usr/bin/env bash
[ -n "${MOCK_LOG:-}" ] && printf 'chown %s\n' "$*" >> "$MOCK_LOG"
exit 0
EOF
    chmod +x "$tdir/bin/chown"

    cat > "$tdir/bin/sudo" <<'EOF'
#!/usr/bin/env bash
[ -n "${MOCK_LOG:-}" ] && printf 'sudo %s\n' "$*" >> "$MOCK_LOG"
[ "${MOCK_SUDO_FAIL:-0}" = "1" ] && exit 1
[ "${1:-}" = "--" ] && shift
exec env MOCK_UID=0 "$@"
EOF
    chmod +x "$tdir/bin/sudo"

    cp "$DNS_BIN" "$tdir/localbin/dns"
    chmod 0755 "$tdir/localbin/dns"
    printf '%s' "$tdir"
}

run_in_env() {
    local tdir="$1"; shift
    env \
        HOME="$tdir/home" \
        DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" \
        DNS_BIN_DIR="$tdir/localbin" \
        DNS_CONFIG_DIR="$tdir/home/.config/dns" \
        MOCK_LOG="$tdir/log/calls.log" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" \
        "$@"
}

# 1. Install produces ONLY single `dns` command and ignores legacy files with no warning.
test_install_single_command_no_legacy() {
    local tdir out
    tdir="$(setup_env install_single)"
    rm -f "$tdir/localbin/dns"
    ln -sf dns "$tdir/localbin/dns-on"
    touch "$tdir/localbin/dnsctl" "$tdir/root/etc/dnsctl.conf"
    out="$(run_in_env "$tdir" bash "$INSTALL_SH" 2>&1)"
    assert_exists "$tdir/localbin/dns" "install creates dns executable"
    assert_contains "$out" "[OK] Installed" "install prints [OK] installed"
    assert_contains "$out" "No shell startup files or system DNS settings were modified" "install confirms no shell/DNS edits"
    assert_contains "$out" "$tdir/home/.config/dns/config" "install prints Home config path"
    assert_exists "$tdir/home/.local/share/dns/install-manifest" "install writes install manifest"
    assert_contains "$(cat "$tdir/home/.local/share/dns/install-manifest")" "BIN_FILE=$tdir/localbin/dns" "manifest records binary path"
    assert_not_contains "$out" "Legacy" "install does not warn about legacy artifacts"
    assert_exists "$tdir/localbin/dnsctl" "install leaves legacy dnsctl untouched"
    assert_exists "$tdir/localbin/dns-on" "install leaves legacy dns-on untouched"
    assert_exists "$tdir/root/etc/dnsctl.conf" "install leaves legacy dnsctl.conf untouched"

    local tdir2
    tdir2="$(setup_env install_clean)"
    rm -f "$tdir2/localbin/dns"
    out="$(run_in_env "$tdir2" bash "$INSTALL_SH" 2>&1)"
    for legacy in dnsctl dns-on dns-off dns-set dns-status; do
        assert_absent "$tdir2/localbin/$legacy" "clean install does not create legacy $legacy"
    done
    assert_absent "$tdir2/root/etc/dnsctl.conf" "clean install creates zero files in /etc"
}

# 2. Unified CLI help, presets, unknown command, and dns on refusal when unset (NO sudo, NO public fallback).
test_cli_surface_and_unset_refusal() {
    local tdir out rc
    tdir="$(setup_env cli_surface)"
    out="$(run_in_env "$tdir" dns help 2>&1)"
    assert_contains "$out" "dns <on|off|set|status|presets|profiles|recover|completion|uninstall|help>" "help shows unified dns commands"
    out="$(run_in_env "$tdir" dns presets 2>&1)"
    assert_contains "$out" "cloudflare" "presets lists cloudflare"
    assert_contains "$out" "quad9" "presets lists quad9"

    rc=0; out="$(run_in_env "$tdir" MOCK_UID=1000 dns on 2>&1)" || rc=$?
    assert_eq "$rc" "5" "dns on refuses with exit 5 when unset"
    assert_contains "$out" "dns set" "dns on refusal instructs user to run dns set"
    assert_absent "$tdir/log/calls.log" "dns on refusal does not prompt sudo when unset"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "dns on refusal does not apply public preset"

    rc=0; out="$(run_in_env "$tdir" dns bogus 2>&1)" || rc=$?
    assert_eq "$rc" "1" "unknown subcommand exits 1"
}

# 3. Home-first config isolation, no sudo when off, zero persistent /etc files, private IP hint, validation.
test_home_first_and_validation() {
    local tdir out rc perm
    tdir="$(setup_env home_first)"

    # Invalid inputs rejected before creating config
    for bad in "01.1.1.1" "999.1.1.1" "example.com" ":::" "2001:db8:::1"; do
        rc=0; run_in_env "$tdir" MOCK_UID=1000 dns set "$bad" >/dev/null 2>&1 || rc=$?
        assert_eq "$rc" "4" "rejects invalid server '$bad'"
    done
    assert_absent "$tdir/home/.config/dns/config" "invalid inputs do not create config"

    # Valid private IPv4 saved without sudo and with mode 0600
    out="$(run_in_env "$tdir" MOCK_UID=1000 dns set 10.0.0.2 10.0.0.3 2>&1)"
    assert_exists "$tdir/home/.config/dns/config" "dns set creates Home config"
    assert_absent "$tdir/root/etc/dnsctl.conf" "dns set does not write /etc/dnsctl.conf"
    assert_not_contains "$(cat "$tdir/log/calls.log" 2>/dev/null || true)" "sudo " "dns set while off does not invoke sudo"
    assert_contains "$out" "[OK] Saved personal DNS: 10.0.0.2 10.0.0.3" "dns set reports saved IPs"
    assert_contains "$out" "Private/loopback DNS IP detected" "dns set prints private IP hint"
    perm="$(stat -c '%a' "$tdir/home/.config/dns/config")"
    assert_eq "$perm" "600" "Home config file has mode 0600"
    perm="$(stat -c '%a' "$tdir/home/.config/dns")"
    assert_eq "$perm" "700" "Home config directory has mode 0700"

    # Status shows saved config & Config path with no legacy warning
    touch "$tdir/root/etc/dnsctl.conf"
    out="$(run_in_env "$tdir" MOCK_UID=1000 dns status --fast 2>&1)"
    assert_contains "$out" "Custom DNS : off" "status reports off"
    assert_contains "$out" "Saved      : 10.0.0.2 10.0.0.3" "status reports saved servers"
    assert_contains "$out" "Config     : $tdir/home/.config/dns/config" "status reports config path"
    assert_contains "$out" "Lookup     : skipped" "status --fast skips lookup"
    assert_not_contains "$out" "Legacy" "status does not warn about legacy /etc/dnsctl.conf"
    rm -f "$tdir/root/etc/dnsctl.conf"

    # Two-user isolation via different HOME + DNS_CONFIG_DIR
    local u2="$tdir/home2"
    mkdir -p "$u2"
    env HOME="$u2" DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns set 192.168.50.53 >/dev/null
    out="$(env HOME="$u2" DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns status --fast 2>&1)"
    assert_contains "$out" "Saved      : 192.168.50.53" "second user has isolated Home config"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "Saved      : 10.0.0.2 10.0.0.3" "first user config untouched by second user"

    # Symlink refusal
    local tdir_sym victim
    tdir_sym="$(setup_env sym_refuse)"
    victim="$tdir_sym/victim"
    printf 'KEEP\n' > "$victim"
    mkdir -p "$tdir_sym/home/.config/dns"
    ln -sf "$victim" "$tdir_sym/home/.config/dns/config"
    rc=0; run_in_env "$tdir_sym" dns set 1.1.1.1 >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "10" "refuses symlink config target with exit 10"
    assert_eq "$(cat "$victim")" "KEEP" "symlink victim file unmodified"

    # Spaces in HOME and DNS_CONFIG_DIR
    local tdir_sp sp_home
    tdir_sp="$(setup_env spaces_home)"
    sp_home="$tdir_sp/my home dir"
    mkdir -p "$sp_home"
    out="$(env HOME="$sp_home" DNS_TEST_MODE=1 DNS_ROOT="$tdir_sp/root" DNS_BIN_DIR="$sp_home/.local/bin" \
        PATH="$tdir_sp/bin:$tdir_sp/localbin:/usr/bin:/bin" "$DNS_BIN" set ::ffff:1.1.1.1 2>&1)"
    assert_exists "$sp_home/.config/dns/config" "handles spaces in HOME path and IPv4-mapped IPv6"
    assert_contains "$out" "::ffff:1.1.1.1" "prints saved IPv4-mapped IPv6"
}

# 4. SUDO_USER Home resolution preserves invoking user's Home config when elevated.
test_sudo_user_home_resolution() {
    local tdir out
    tdir="$(setup_env sudo_user)"
    local invoker="$tdir/invoker_home"
    local root_home="$tdir/root_home"
    mkdir -p "$invoker/.config/dns" "$root_home"
    printf 'SERVERS="10.20.30.40"\n' > "$invoker/.config/dns/config"
    out="$(env HOME="$root_home" SUDO_USER="alice" \
        MOCK_PASSWD_LINE="alice:x:1001:1001:Alice:$invoker:/bin/bash" \
        DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" MOCK_LOG="$tdir/log/calls.log" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" \
        dns on --no-verify 2>&1)"
    assert_contains "$out" "Custom DNS enabled: 10.20.30.40" "SUDO_USER resolves invoking user's Home config"
    assert_contains "$out" "$invoker/.config/dns/config" "output shows invoking user's config path"

    # Active dns set preserves invoking user ownership via chown
    run_in_env "$tdir" env HOME="$root_home" SUDO_USER="alice" \
        MOCK_PASSWD_LINE="alice:x:1001:1001:Alice:$invoker:/bin/bash" \
        env -u DNS_CONFIG_DIR \
        dns set --no-verify 10.20.30.50 >/dev/null
    assert_contains "$(cat "$tdir/log/calls.log")" "chown 1001:1001" "active elevated write preserves caller UID:GID"
}

# 5. All 3 backends: enable, update while active, rollback on lookup/apply/write failure, disable.
test_backends_and_rollback() {
    local tdir out rc

    # openresolv
    tdir="$(setup_env be_openresolv)"
    run_in_env "$tdir" dns set 10.1.1.1 >/dev/null
    out="$(run_in_env "$tdir" dns on 2>&1)"
    assert_contains "$out" "Manager: openresolv" "openresolv enabled"
    assert_contains "$out" "Lookup (example.com): ok" "openresolv lookup verified"
    # Lookup failure rolls back
    rc=0; out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.9.9.9 2>&1)" || rc=$?
    assert_eq "$rc" "8" "lookup failure exits 8"
    assert_contains "$out" "rolled back" "lookup failure prints rollback confirmation"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.1.1" "rollback preserves prior openresolv IP"
    # Retry succeeds on attempt 2
    out="$(run_in_env "$tdir" MOCK_LOOKUP_SUCCEED_ON=2 dns set 10.2.2.2 2>&1)"
    assert_contains "$out" "Saved personal DNS: 10.2.2.2" "retry lookup succeeds on attempt 2"
    # Custom DNS_TEST_DOMAIN
    out="$(run_in_env "$tdir" DNS_TEST_DOMAIN="corp.local" dns on 2>&1)"
    assert_contains "$out" "Lookup (corp.local): ok" "honors DNS_TEST_DOMAIN"
    # Apply failure rolls back
    rc=0; run_in_env "$tdir" MOCK_RC_FAIL=1 dns set 10.3.3.3 >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "7" "backend apply failure exits 7"
    # Config write failure while active rolls back active DNS
    local victim_act="$tdir/victim_act"
    printf 'KEEP\n' > "$victim_act"
    mv "$tdir/home/.config/dns/config" "$tdir/home/.config/dns/config.saved"
    ln -sf "$victim_act" "$tdir/home/.config/dns/config"
    rc=0; out="$(run_in_env "$tdir" dns set --no-verify 10.4.4.4 2>&1)" || rc=$?
    assert_eq "$rc" "10" "active config symlink write failure exits 10"
    assert_contains "$out" "previous DNS restored" "active config write failure reports rollback"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.2.2.2" "write failure rolls back openresolv IP"
    assert_eq "$(cat "$victim_act")" "KEEP" "active symlink victim file untouched"
    rm -f "$tdir/home/.config/dns/config"
    mv "$tdir/home/.config/dns/config.saved" "$tdir/home/.config/dns/config"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_contains "$out" "Custom DNS disabled" "openresolv disabled cleanly"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "openresolv interface removed"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_contains "$out" "[SKIP] Custom DNS is already off" "dns off is idempotent"

    # NetworkManager
    tdir="$(setup_env be_nm NetworkManager)"
    run_in_env "$tdir" dns set 2001:4860:4860::8888 8.8.8.8 >/dev/null
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_contains "$out" "Manager: NetworkManager" "NM backend enabled"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "NM drop-in created under /run"
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "NM drop-in NOT created under /etc"
    assert_contains "$out" "skipped (--no-verify)" "output notes skipped verification"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "NM drop-in removed on off"
    assert_contains "$(cat "$tdir/log/calls.log")" "nmcli general reload conf" "NM reloaded on off"

    # systemd-resolved
    tdir="$(setup_env be_resolved systemd-resolved)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    out="$(run_in_env "$tdir" MOCK_IFACE="wlan0" dns on --no-verify 2>&1)"
    assert_contains "$out" "Manager: systemd-resolved" "systemd-resolved enabled"
    assert_contains "$(cat "$tdir/root/run/dns.resolved.state")" "INTERFACE=wlan0" "resolved state records iface"
    run_in_env "$tdir" dns off >/dev/null
    assert_absent "$tdir/root/run/dns.resolved.state" "resolved state removed on off"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert wlan0" "resolved reverted iface on off"
}

# 6. Lock contention check.
test_lock_contention() {
    local tdir rc out
    tdir="$(setup_env lock_test)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    mkdir -p "$tdir/root/run/dnsctl"
    (
        flock -x 9
        sleep 1
    ) 9<"$tdir/root/run/dnsctl" &
    local holder=$!
    sleep 0.1
    rc=0; out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    kill "$holder" 2>/dev/null || true
    wait "$holder" 2>/dev/null || true
    assert_eq "$rc" "6" "concurrent mutation exits 6 when locked"
    assert_contains "$out" "Another dns command is already running" "clear lock error message"
}

# 7. Single-source uninstall (missing binary via wrapper, ALL 3 backends reloaded/reverted, temp leftovers, legacy untouched, --dry-run, rmdir).
test_uninstall_complete_and_missing_binary() {
    local tdir out

    # Missing binary + openresolv + NM + resolved + temp leftovers + legacy untouched
    tdir="$(setup_env uninst_all)"
    rm -f "$tdir/localbin/dns"
    # Legacy files must remain completely untouched
    ln -sf dnsctl "$tdir/localbin/dns-on"
    touch "$tdir/localbin/dnsctl" "$tdir/localbin/dns-off" "$tdir/localbin/dns-set" "$tdir/localbin/dns-status"
    printf 'nameserver 1.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns"
    printf 'nameserver 8.8.8.8\n' > "$tdir/root/run/resolvconf/interfaces/dnsctl"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=1.1.1.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    printf '[global-dns-domain-*]\nservers=8.8.8.8\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf"
    touch "$tdir/root/run/NetworkManager/conf.d/99-dns.conf.Ab12Cd"
    printf 'INTERFACE=eth0\nSERVERS=1.1.1.1\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=local\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"
    printf 'INTERFACE=eth1\nSERVERS=8.8.8.8\n' > "$tdir/root/run/dnsctl.resolved.state"
    touch "$tdir/root/run/dns.resolved.state.Xy98Zw"
    touch "$tdir/root/run/dns.lock" "$tdir/root/run/dnsctl.lock" "$tdir/root/etc/dnsctl.conf"
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.0.0.2"\n' > "$tdir/home/.config/dns/config"
    touch "$tdir/home/.config/dns/config.Za34Bc"

    # First --dry-run must NOT change anything
    out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" --dry-run 2>&1)"
    assert_contains "$out" "[DRY-RUN]" "dry-run outputs preview lines"
    assert_exists "$tdir/home/.config/dns/config" "dry-run keeps config"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "dry-run keeps NM drop-in"

    # Real uninstall via wrapper (delegates to repo linux/bin/dns)
    out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" 2>&1)"
    assert_contains "$out" "[OK] Verified: all DNS overrides restored and all dns files removed." "uninstall prints verified success"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvconf -d dns" "missing-binary uninstall reverts openresolv dns"
    assert_not_contains "$(cat "$tdir/log/calls.log")" "resolvconf -d dnsctl" "uninstall ignores legacy openresolv dnsctl"
    assert_contains "$(cat "$tdir/log/calls.log")" "nmcli general reload conf" "missing-binary uninstall reloads NetworkManager"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert eth0" "missing-binary uninstall reverts resolved eth0"
    assert_not_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert eth1" "uninstall ignores legacy resolved eth1"
    for p in \
        "$tdir/root/run/resolvconf/interfaces/dns" \
        "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" \
        "$tdir/root/run/NetworkManager/conf.d/99-dns.conf.Ab12Cd" \
        "$tdir/root/run/dns.resolved.state" "$tdir/root/run/dns.resolved.state.Xy98Zw" \
        "$tdir/home/.config/dns/config" "$tdir/home/.config/dns/config.Za34Bc" \
        "$tdir/home/.config/dns"; do
        assert_absent "$p" "removed $p"
    done
    for lp in \
        "$tdir/localbin/dns-on" "$tdir/localbin/dnsctl" "$tdir/localbin/dns-off" \
        "$tdir/localbin/dns-set" "$tdir/localbin/dns-status" \
        "$tdir/root/run/resolvconf/interfaces/dnsctl" \
        "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf" \
        "$tdir/root/run/dnsctl.resolved.state" \
        "$tdir/root/run/dnsctl.lock" \
        "$tdir/root/etc/dnsctl.conf"; do
        assert_exists "$lp" "legacy file untouched: $lp"
    done

    assert_exists "$tdir/root/run/dns.lock" "transient lock file intentionally left in place (tmpfs)"
    # Idempotent second run
    out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" 2>&1)"
    assert_contains "$out" "[SKIP] Nothing to remove" "second uninstall is idempotent"

    # Preserves non-empty config dir containing unrelated file
    tdir="$(setup_env uninst_keep_dir)"
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.0.0.2"\n' > "$tdir/home/.config/dns/config"
    printf 'unrelated\n' > "$tdir/home/.config/dns/my-notes.txt"
    out="$(run_in_env "$tdir" dns uninstall 2>&1)"
    assert_absent "$tdir/localbin/dns" "dns uninstall removes itself"
    assert_absent "$tdir/home/.config/dns/config" "dns uninstall removes config"
    assert_exists "$tdir/home/.config/dns/my-notes.txt" "dns uninstall preserves unrelated user file"
    assert_contains "$out" "Kept non-empty directory" "dns uninstall reports kept dir"
}

# 8. Honest non-zero failure when uninstall cannot revert/remove an item (no silent success).
test_uninstall_honest_failure() {
    local tdir out rc
    tdir="$(setup_env uninst_fail)"
    printf 'nameserver 1.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns"
    rc=0; out="$(run_in_env "$tdir" MOCK_RC_FAIL=1 bash "$UNINSTALL_SH" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "uninstall exits 1 when reversion fails"
    assert_contains "$out" "[FAIL] Uninstall incomplete" "uninstall reports incomplete status"
    assert_contains "$out" "sudo resolvconf -d dns" "uninstall prints manual recovery command"
    assert_not_contains "$out" "Verified: all DNS overrides restored" "uninstall does not claim false success"

    # Elevation failure also fails honestly and leaves the override in place
    rc=0; out="$(run_in_env "$tdir" MOCK_UID=1000 MOCK_SUDO_FAIL=1 bash "$UNINSTALL_SH" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "uninstall exits 1 when sudo elevation fails"
    assert_not_contains "$out" "Verified: all DNS overrides restored" "sudo-failed uninstall does not claim false success"
    assert_exists "$tdir/root/run/resolvconf/interfaces/dns" "sudo-failed uninstall leaves override untouched"

    # NetworkManager stopped: removes drop-in and warns live reload skipped
    tdir="$(setup_env uninst_nm_stopped)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=1.1.1.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    out="$(run_in_env "$tdir" MOCK_NM_STATE="stopped" bash "$UNINSTALL_SH" 2>&1)"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "removes NM drop-in even when NM stopped"
    assert_contains "$out" "NetworkManager is not running" "warns NM reload skipped when stopped"
}

# 9. Root `install` and `uninstall` launchers: Linux-only, pinned tag, DNS_BASE_URL override, remote uninstall with/without dns, failed & partial downloads.
test_root_launchers() {
    local tdir out rc os curl_log
    tdir="$(setup_env launchers)"
    curl_log="$tdir/log/curl.log"

    # Non-Linux rejection for both install and uninstall
    for os in Darwin FreeBSD MINGW64_NT-10.0 MSYS_NT-10.0 CYGWIN_NT-10.0 unknown; do
        cat > "$tdir/bin/uname" <<EOF
#!/usr/bin/env bash
echo "$os"
EOF
        chmod +x "$tdir/bin/uname"
        rc=0; out="$(run_in_env "$tdir" bash "$INSTALL_ROOT" 2>&1)" || rc=$?
        assert_eq "$rc" "1" "install rejects OS $os"
        assert_contains "$out" "Only Linux is supported" "install explains Linux-only for $os"
        rc=0; out="$(run_in_env "$tdir" bash "$UNINSTALL_ROOT" 2>&1)" || rc=$?
        assert_eq "$rc" "1" "uninstall rejects OS $os"
        assert_contains "$out" "Only Linux is supported" "uninstall explains Linux-only for $os"
    done

    # Remote curl simulation for install and uninstall (piped stdin)
    cat > "$tdir/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo Linux
EOF
    cat > "$tdir/bin/curl" <<EOF
#!/usr/bin/env bash
set -euo pipefail
url=""; out=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        -o) out="\$2"; shift 2 ;;
        --proto|--proto-redir|--connect-timeout|--max-time|--max-filesize) shift 2 ;;
        -*) shift ;;
        *) url="\$1"; shift ;;
    esac
done
printf '%s\n' "\$url" >> "$curl_log"
if [ "\${MOCK_CURL_FAIL:-0}" = "1" ]; then
    exit 22
fi
if [ "\${MOCK_CURL_PARTIAL_INSTALL:-0}" = "1" ]; then
    case "\$url" in
        */linux/install.sh) cp "$INSTALL_SH" "\$out"; exit 0 ;;
        */linux/bin/dns) exit 22 ;;
    esac
fi
if [ "\${MOCK_CURL_EMPTY:-0}" = "1" ]; then
    : > "\$out"
    exit 0
fi
if [ "\${MOCK_CURL_TRUNCATED:-0}" = "1" ]; then
    printf '#!/usr/bin/env bash\nif [ 1 -eq 1 ]; then\n' > "\$out"
    exit 0
fi
case "\$url" in
    */linux/install.sh) cp "$INSTALL_SH" "\$out" ;;
    */linux/bin/dns)    cp "$DNS_BIN" "\$out" ;;
    *) exit 22 ;;
esac
EOF
    chmod +x "$tdir/bin/uname" "$tdir/bin/curl"
    rm -f "$tdir/localbin/dns"

    # Default URL uses pinned tag v1.0.2, not main
    out="$(run_in_env "$tdir" bash -s < "$INSTALL_ROOT" 2>&1)"
    assert_exists "$tdir/localbin/dns" "remote curl install installs dns"
    assert_contains "$out" "[OK] Installed" "remote install prints [OK]"
    assert_contains "$(cat "$curl_log")" "/v1.0.2/linux/install.sh" "remote install defaults to tagged release v1.0.2"
    assert_not_contains "$(cat "$curl_log")" "/main/" "remote install does not download from main"

    # DNS_BASE_URL override is honored
    : > "$curl_log"
    out="$(run_in_env "$tdir" DNS_BASE_URL="https://mirror.example/custom" bash -s -- --dry-run < "$UNINSTALL_ROOT" 2>&1)"
    assert_contains "$out" "[DRY-RUN]" "remote curl uninstall supports --dry-run"
    assert_exists "$tdir/localbin/dns" "remote dry-run keeps dns"
    assert_contains "$(cat "$curl_log")" "https://mirror.example/custom/linux/bin/dns" "remote uninstall honors DNS_BASE_URL override"

    # Remote uninstall WITH dns installed
    : > "$curl_log"
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.0.0.2"\n' > "$tdir/home/.config/dns/config"
    out="$(run_in_env "$tdir" bash -s < "$UNINSTALL_ROOT" 2>&1)"
    assert_absent "$tdir/localbin/dns" "remote curl uninstall removes installed dns"
    assert_absent "$tdir/home/.config/dns/config" "remote curl uninstall removes config"
    assert_contains "$out" "[OK] Verified:" "remote curl uninstall verifies clean state"
    assert_contains "$(cat "$curl_log")" "/v1.0.2/linux/bin/dns" "remote uninstall defaults to tagged release v1.0.2"

    # Remote uninstall WITHOUT dns installed (already deleted)
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.0.0.3"\n' > "$tdir/home/.config/dns/config"
    printf 'nameserver 1.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns"
    assert_absent "$tdir/localbin/dns" "precondition: dns binary already deleted"
    out="$(run_in_env "$tdir" bash -s < "$UNINSTALL_ROOT" 2>&1)"
    assert_absent "$tdir/home/.config/dns/config" "remote uninstall without installed dns removes config"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "remote uninstall without installed dns reverts openresolv"
    assert_contains "$out" "[OK] Verified:" "remote uninstall without installed dns verifies clean state"

    # Failed download leaves system unchanged (both install and uninstall)
    mkdir -p "$tdir/home/.config/dns"
    printf 'KEEP=1\n' > "$tdir/home/.config/dns/config"
    printf 'KEEP_BIN\n' > "$tdir/localbin/dns"
    rc=0; out="$(run_in_env "$tdir" MOCK_CURL_FAIL=1 bash -s < "$INSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "failed remote install exits non-zero"
    assert_eq "$(cat "$tdir/localbin/dns")" "KEEP_BIN" "failed remote install leaves existing binary unchanged"
    rc=0; out="$(run_in_env "$tdir" MOCK_CURL_FAIL=1 bash -s < "$UNINSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "failed remote uninstall exits non-zero"
    assert_exists "$tdir/localbin/dns" "failed remote uninstall leaves binary untouched"
    assert_eq "$(cat "$tdir/home/.config/dns/config")" "KEEP=1" "failed remote uninstall leaves config untouched"

    # Partial/truncated/empty downloads never execute anything and leave system unchanged
    rc=0; out="$(run_in_env "$tdir" MOCK_CURL_PARTIAL_INSTALL=1 bash -s < "$INSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "partial remote install exits non-zero"
    assert_eq "$(cat "$tdir/localbin/dns")" "KEEP_BIN" "partial remote install leaves binary unchanged"
    rc=0; out="$(run_in_env "$tdir" MOCK_CURL_EMPTY=1 bash -s < "$UNINSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "empty remote uninstall download exits non-zero"
    assert_eq "$(cat "$tdir/home/.config/dns/config")" "KEEP=1" "empty remote uninstall leaves config unchanged"
    rc=0; out="$(run_in_env "$tdir" MOCK_CURL_TRUNCATED=1 bash -s < "$UNINSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "truncated remote uninstall download exits non-zero"
    assert_eq "$(cat "$tdir/home/.config/dns/config")" "KEEP=1" "truncated remote uninstall leaves config unchanged"
}

# 10. Behavioral parity across `dns uninstall`, `linux/uninstall.sh`, and root `uninstall`.
test_uninstall_parity() {
    seed_uninstall_fixture() {
        local tdir="$1"
        printf 'nameserver 1.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns"
        printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=1.1.1.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
        touch "$tdir/root/run/NetworkManager/conf.d/99-dns.conf.Ab12Cd"
        printf 'INTERFACE=eth0\nSERVERS=1.1.1.1\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=local\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"
        touch "$tdir/root/run/dns.lock"
        mkdir -p "$tdir/home/.config/dns"
        printf 'SERVERS="10.0.0.2"\n' > "$tdir/home/.config/dns/config"
        printf 'keep\n' > "$tdir/home/.config/dns/notes.txt"
    }

    local d_cli d_sh d_root out_cli out_sh out_root rc_cli=0 rc_sh=0 rc_root=0
    d_cli="$(setup_env parity_cli all)"
    d_sh="$(setup_env parity_sh all)"
    d_root="$(setup_env parity_root all)"
    seed_uninstall_fixture "$d_cli"
    seed_uninstall_fixture "$d_sh"
    seed_uninstall_fixture "$d_root"

    out_cli="$(run_in_env "$d_cli" dns uninstall --dry-run 2>&1)"
    out_sh="$(run_in_env "$d_sh" bash "$UNINSTALL_SH" --dry-run 2>&1)"
    out_root="$(run_in_env "$d_root" bash "$UNINSTALL_ROOT" --dry-run 2>&1)"
    assert_eq "${out_cli//$d_cli/<TDIR>}" "${out_sh//$d_sh/<TDIR>}" "uninstall.sh --dry-run output parity"
    out_root="${out_root#*$'\n'}"
    assert_eq "${out_cli//$d_cli/<TDIR>}" "${out_root//$d_root/<TDIR>}" "root uninstall --dry-run output parity"

    out_cli="$(run_in_env "$d_cli" dns uninstall 2>&1)" || rc_cli=$?
    out_sh="$(run_in_env "$d_sh" bash "$UNINSTALL_SH" 2>&1)" || rc_sh=$?
    out_root="$(run_in_env "$d_root" bash "$UNINSTALL_ROOT" 2>&1)" || rc_root=$?
    assert_eq "$rc_cli" "$rc_sh" "uninstall.sh exit code parity on clean run"
    assert_eq "$rc_cli" "$rc_root" "root uninstall exit code parity on clean run"
    assert_eq "${out_cli//$d_cli/<TDIR>}" "${out_sh//$d_sh/<TDIR>}" "uninstall.sh output parity on clean run"
    out_root="${out_root#*$'\n'}"
    assert_eq "${out_cli//$d_cli/<TDIR>}" "${out_root//$d_root/<TDIR>}" "root uninstall output parity on clean run"
    assert_exists "$d_cli/home/.config/dns/notes.txt" "cli uninstall preserves unrelated file"
    assert_exists "$d_sh/home/.config/dns/notes.txt" "wrapper uninstall preserves unrelated file"
    assert_exists "$d_root/home/.config/dns/notes.txt" "root uninstall preserves unrelated file"
}

# 12. Signal rollback restores prior DNS and exits 9 when interrupted mid-mutation.
test_signal_rollback() {
    local tdir out rc=0
    tdir="$(setup_env sig_rollback openresolv)"
    run_in_env "$tdir" dns set 10.1.1.1 >/dev/null
    run_in_env "$tdir" dns on --no-verify >/dev/null

    # Make lookup fail attempt 1, then have mock sleep (direct child of dns) send SIGTERM while rollback is armed.
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
kill -TERM "$PPID" 2>/dev/null || true
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.9.9.9 2>&1)" || rc=$?
    assert_eq "$rc" "9" "SIGTERM mid-mutation exits 9"
    assert_contains "$out" "previous DNS restored" "signal rollback prints confirmation"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.1.1" "signal rollback restores prior openresolv IP"
}

# 13. systemd-resolved default-interface switch reverts previous iface and records new iface.
test_resolved_interface_switch() {
    local tdir out
    tdir="$(setup_env resolved_switch systemd-resolved)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    run_in_env "$tdir" MOCK_IFACE="eth0" dns on --no-verify >/dev/null
    out="$(run_in_env "$tdir" MOCK_IFACE="wlan0" dns set --no-verify 9.9.9.9 2>&1)"
    assert_contains "$out" "Saved personal DNS: 9.9.9.9" "resolved interface switch saves new IP"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert eth0" "resolved interface switch reverts previous eth0"
    assert_contains "$(cat "$tdir/root/run/dns.resolved.state")" "INTERFACE=wlan0" "resolved state records new wlan0 iface"
}

# 14. Malformed or partial config files are safely ignored.
test_malformed_config_recovery() {
    local tdir out rc bad
    tdir="$(setup_env malformed_cfg openresolv)"
    mkdir -p "$tdir/home/.config/dns"
    for bad in "BROKEN_LINE" "UNKNOWN=1.1.1.1" "SERVERS=" "SERVERS=\"999.999.999.999\"" "SERVERS=\"1.1.1.1 bad\""; do
        printf '%s\n' "$bad" > "$tdir/home/.config/dns/config"
        out="$(run_in_env "$tdir" dns status --fast 2>&1)"
        assert_contains "$out" "Saved      : none" "malformed config '$bad' treated as unset in status"
        rc=0; run_in_env "$tdir" dns on >/dev/null 2>&1 || rc=$?
        assert_eq "$rc" "5" "malformed config '$bad' refuses dns on with exit 5"
    done
}

# 15. Regression: cross-manager override discovery and cleanup (status, off, failure recovery hint).
test_cross_manager_override_handling() {
    local tdir out rc=0
    tdir="$(setup_env cross_mgr all)"

    # Active NetworkManager override while openresolv is top detected manager (inactive)
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.8.0.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    printf 'nameserver 10.8.0.1\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "Custom DNS : on" "cross-manager status detects active NM override when openresolv is installed"
    assert_contains "$out" "NetworkManager" "cross-manager status reports NetworkManager"
    assert_contains "$out" "does not survive a reboot" "status notes NM override is ephemeral"

    out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "0" "cross-manager off exits 0 when NM override removed"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "cross-manager off removes NM drop-in"
    assert_contains "$out" "NetworkManager" "cross-manager off reports NetworkManager removal"

    # Multiple simultaneous overrides (openresolv + NetworkManager + systemd-resolved)
    printf 'nameserver 10.1.0.1\n' > "$tdir/root/run/resolvconf/interfaces/dns"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.2.0.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    printf 'INTERFACE=wlan0\nSERVERS=10.3.0.1\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=corp.local\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "openresolv" "multi-override status lists openresolv"
    assert_contains "$out" "NetworkManager" "multi-override status lists NetworkManager"
    assert_contains "$out" "systemd-resolved" "multi-override status lists systemd-resolved"
    rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "0" "multi-override off exits 0"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "multi-override off removes openresolv"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "multi-override off removes NM"
    assert_absent "$tdir/root/run/dns.resolved.state" "multi-override off removes resolved state"

    # Failing removal exits non-zero and prints manual recovery command
    printf 'INTERFACE=eth0\nSERVERS=10.9.0.1\n' > "$tdir/root/run/dns.resolved.state"
    rc=0; out="$(run_in_env "$tdir" MOCK_RESOLVED_FAIL=1 dns off 2>&1)" || rc=$?
    assert_eq "$rc" "7" "cross-manager off exits 7 when removal fails"
    assert_contains "$out" "systemd-resolved" "cross-manager off failure names systemd-resolved"
    assert_contains "$out" "resolvectl revert eth0" "cross-manager off failure prints manual recovery command"
    rm -f "$tdir/root/run/dns.resolved.state"
}

# 16. Regression: sudo re-exec preserves only allowlisted tool env vars.
test_sudo_env_allowlist() {
    local tdir out slog
    tdir="$(setup_env sudo_env openresolv)"
    slog="$tdir/log/calls.log"
    mkdir -p "$tdir/custom_xdg/dns" "$tdir/root_home"
    printf 'SERVERS="10.5.5.5"\n' > "$tdir/custom_xdg/dns/config"

    # Simulate real sudo clearing caller env except explicit env args
    cat > "$tdir/bin/sudo" <<EOF
#!/usr/bin/env bash
printf 'sudo %s\n' "\$*" >> "$slog"
[ "\${1:-}" = "--" ] && shift
exec env -i PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" HOME="$tdir/root_home" MOCK_UID=0 MOCK_LOG="$slog" "\$@"
EOF
    chmod +x "$tdir/bin/sudo"

    # Custom XDG_CONFIG_HOME + DNS_TEST_DOMAIN + unrelated var
    out="$(env HOME="$tdir/home" DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        XDG_CONFIG_HOME="$tdir/custom_xdg" DNS_TEST_DOMAIN="internal.test" \
        UNRELATED_SECRET="do_not_forward" \
        MOCK_UID=1000 MOCK_LOG="$slog" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" \
        dns on 2>&1 || true)"
    assert_contains "$(cat "$slog")" "DNS_TEST_DOMAIN=internal.test" "sudo passes through DNS_TEST_DOMAIN"
    assert_contains "$(cat "$slog")" "XDG_CONFIG_HOME=$tdir/custom_xdg" "sudo passes through XDG_CONFIG_HOME"
    assert_contains "$(cat "$slog")" "DNS_ROOT=$tdir/root" "sudo passes through DNS_ROOT only in explicit test mode"
    assert_contains "$(cat "$slog")" "DNS_TEST_MODE=1" "sudo passes through DNS_TEST_MODE in test mode"
    assert_not_contains "$(cat "$slog")" "UNRELATED_SECRET" "sudo does not forward unrelated env vars"
    assert_not_contains "$(cat "$slog")" "DNS_CONFIG_DIR=" "sudo does not inject unset DNS_CONFIG_DIR"

    # Custom DNS_CONFIG_DIR explicitly set
    : > "$slog"
    mkdir -p "$tdir/explicit_cfg"
    printf 'SERVERS="10.6.6.6"\n' > "$tdir/explicit_cfg/config"
    run_in_env "$tdir" env DNS_CONFIG_DIR="$tdir/explicit_cfg" DNS_TEST_DOMAIN="corp.test" \
        MOCK_UID=1000 dns on >/dev/null 2>&1 || true
    assert_contains "$(cat "$slog")" "DNS_CONFIG_DIR=$tdir/explicit_cfg" "sudo passes through DNS_CONFIG_DIR"
    assert_contains "$(cat "$slog")" "DNS_TEST_DOMAIN=corp.test" "sudo passes through DNS_TEST_DOMAIN with DNS_CONFIG_DIR"

    # Normal mode: path overrides that aim privileged operations are NEVER
    # forwarded. Mock sudo only logs (never execs), so no real paths are touched.
    cat > "$tdir/bin/sudo" <<EOF
#!/usr/bin/env bash
printf 'sudo %s\n' "\$*" >> "$slog"
exit 0
EOF
    chmod +x "$tdir/bin/sudo"
    mkdir -p "$tdir/home/custom_xdg/dns"
    printf 'SERVERS="10.7.7.7"\n' > "$tdir/home/custom_xdg/dns/config"
    : > "$slog"
    env HOME="$tdir/home" DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        DNS_COMPLETION_FILE="$tdir/evil-completion" \
        XDG_CONFIG_HOME="$tdir/home/custom_xdg" DNS_TEST_DOMAIN="internal.test" \
        UNRELATED_SECRET="do_not_forward" \
        MOCK_UID=1000 MOCK_LOG="$slog" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" \
        dns on >/dev/null 2>&1 || true
    assert_not_contains "$(cat "$slog")" "DNS_ROOT=" "normal mode never forwards DNS_ROOT to sudo"
    assert_not_contains "$(cat "$slog")" "DNS_BIN_DIR=" "normal mode never forwards DNS_BIN_DIR to sudo"
    assert_not_contains "$(cat "$slog")" "DNS_COMPLETION_FILE=" "normal mode never forwards DNS_COMPLETION_FILE to sudo"
    assert_not_contains "$(cat "$slog")" "UNRELATED_SECRET" "normal mode does not forward unrelated env vars"
    assert_contains "$(cat "$slog")" "XDG_CONFIG_HOME=$tdir/home/custom_xdg" "normal mode forwards in-Home XDG_CONFIG_HOME"
    assert_contains "$(cat "$slog")" "$tdir/localbin/dns" "sudo re-executes the canonical executable path"
}

# 17. Regression: direct dig verification, 1-of-N success, 3s timeout, and indirect fallback note.
test_direct_dig_lookup_and_timeout() {
    local tdir out rc=0 dig_log
    tdir="$(setup_env dig_lookup openresolv)"
    dig_log="$tdir/log/dig.log"
    run_in_env "$tdir" dns set 10.10.10.1 10.10.10.2 >/dev/null

    # Without dig: fallback to system lookup with indirect note and 3s timeout
    rm -f "$tdir/bin/dig"
    mkdir -p "$tdir/nodig_usrbin"
    local tool
    for tool in bash env cat grep sed awk tr mkdir rm cp chmod mv stat ln touch printf readlink dirname basename id flock timeout getent sleep chown sudo uname mktemp; do
        [ -x "/usr/bin/$tool" ] && ln -sf "/usr/bin/$tool" "$tdir/nodig_usrbin/$tool"
    done
    cat > "$tdir/bin/timeout" <<'EOF'
#!/usr/bin/env bash
[ -n "${MOCK_LOG:-}" ] && printf 'timeout %s\n' "$*" >> "$MOCK_LOG"
shift
exec "$@"
EOF
    chmod +x "$tdir/bin/timeout"
    out="$(env HOME="$tdir/home" DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        DNS_CONFIG_DIR="$tdir/home/.config/dns" MOCK_LOG="$tdir/log/calls.log" \
        PATH="$tdir/bin:$tdir/localbin:$tdir/nodig_usrbin" \
        dns on 2>&1)"
    assert_contains "$out" "indirect" "lookup without dig states check is indirect"
    assert_contains "$(cat "$tdir/log/calls.log")" "timeout 3 " "indirect lookup uses 3-second default timeout"
    run_in_env "$tdir" dns off >/dev/null

    # With dig: dead servers fail even though getent succeeds
    cat > "$tdir/bin/dig" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$dig_log"
if [ "\${MOCK_DIG_DEAD:-0}" = "1" ]; then
    exit 9
fi
if [ "\${MOCK_DIG_SECOND_ONLY:-0}" = "1" ]; then
    if [[ "\$*" == *"@10.10.10.2"* ]]; then
        printf ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1\n;; ANSWER: 1\nexample.com. 300 IN A 93.184.216.34\n'
        exit 0
    fi
    exit 9
fi
printf ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1\n;; ANSWER: 1\nexample.com. 300 IN A 93.184.216.34\n'
exit 0
EOF
    chmod +x "$tdir/bin/dig"

    : > "$dig_log"
    rc=0; out="$(run_in_env "$tdir" MOCK_DIG_DEAD=1 dns on 2>&1)" || rc=$?
    assert_eq "$rc" "8" "direct dig failure exits 8 even when getent succeeds"
    assert_contains "$(cat "$dig_log")" "+time=3" "dig query uses 3-second default timeout"
    assert_contains "$(cat "$dig_log")" "@10.10.10.1" "dig queries first configured server directly"
    assert_contains "$(cat "$dig_log")" "@10.10.10.2" "dig queries second configured server directly"

    # With dig: succeeds if at least one configured server answers
    : > "$dig_log"
    out="$(run_in_env "$tdir" MOCK_DIG_SECOND_ONLY=1 dns on 2>&1)"
    assert_contains "$out" "Custom DNS enabled: 10.10.10.1 10.10.10.2" "direct dig succeeds when at least one server answers"
    assert_not_contains "$out" "indirect" "direct dig output does not say indirect"
}

# 18. Regression: honest signal interruption messages (nothing changed, restored, restore failed + hint).
test_honest_signal_messages() {
    local tdir out rc=0

    # Case A: signal before rollback is armed -> nothing changed (trigger via direct child flock)
    tdir="$(setup_env sig_unchanged openresolv)"
    run_in_env "$tdir" dns set 10.1.1.1 >/dev/null
    cat > "$tdir/bin/flock" <<'EOF'
#!/usr/bin/env bash
kill -TERM "$PPID" 2>/dev/null || true
exit 0
EOF
    chmod +x "$tdir/bin/flock"
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "9" "pre-change SIGTERM exits 9"
    assert_contains "$out" "nothing changed" "pre-change SIGTERM reports nothing changed"
    assert_not_contains "$out" "previous DNS restored" "pre-change SIGTERM does not falsely claim restored"

    # Case B: signal during armed mutation when rollback FAILS -> failed + manual recovery command
    tdir="$(setup_env sig_rb_fail openresolv)"
    run_in_env "$tdir" dns set 10.1.1.1 >/dev/null
    run_in_env "$tdir" dns on --no-verify >/dev/null
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
kill -TERM "$PPID" 2>/dev/null || true
exit 0
EOF
    cat > "$tdir/bin/resolvconf" <<'EOF'
#!/usr/bin/env bash
# openresolv mock
set -euo pipefail
IFACE_DIR="${DNS_ROOT}/run/resolvconf/interfaces"
mkdir -p "$IFACE_DIR"
if [ "${1:-}" = "-l" ]; then
    [ -f "$IFACE_DIR/$2" ] && cat "$IFACE_DIR/$2"
    exit 0
fi
if [ -f "${DNS_ROOT}/fail_next_rc" ]; then
    exit 1
fi
while [ $# -gt 0 ]; do
    case "$1" in
        -a)
            cat > "$IFACE_DIR/$2"
            touch "${DNS_ROOT}/fail_next_rc"
            exit 0 ;;
        -d) rm -f "$IFACE_DIR/$2"; exit 0 ;;
        *) shift ;;
    esac
done
EOF
    chmod +x "$tdir/bin/sleep" "$tdir/bin/resolvconf"
    rc=0; out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.9.9.9 2>&1)" || rc=$?
    assert_eq "$rc" "9" "SIGTERM with failed rollback exits 9"
    assert_contains "$out" "failed to restore" "failed rollback reports failure honestly"
    assert_not_contains "$out" "previous DNS restored" "failed rollback does not falsely claim restored"
    assert_contains "$out" "sudo resolvconf -d dns" "failed rollback prints manual recovery command"
}

# 19. Ephemeral /run NetworkManager drop-in and safe migration of old /etc drop-in.
test_nm_ephemeral_and_etc_migration() {
    local tdir out
    tdir="$(setup_env nm_mig NetworkManager)"

    # Tool-managed old /etc file is removed on `on`, new override written under /run
    run_in_env "$tdir" dns set 10.20.0.1 >/dev/null
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=8.8.8.8\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf"
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "old managed /etc NM file removed on on"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "new NM override written under /run"
    assert_contains "$out" "Removed old managed NetworkManager drop-in" "reports migration removal"

    # Tool-managed old /etc file is removed on `off`
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=8.8.8.8\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf"
    run_in_env "$tdir" dns off >/dev/null
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "old managed /etc NM file removed on off"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "/run NM file removed on off"

    # Unmanaged /etc/NetworkManager/conf.d/99-dns.conf (no marker) is NEVER touched
    printf '[global-dns-domain-*]\nservers=1.2.3.4\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf"
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_exists "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "unmanaged /etc NM file left untouched on on"
    assert_contains "$out" "Unmanaged file left untouched" "warns about unmanaged /etc NM file"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_exists "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "unmanaged /etc NM file left untouched on off"
    out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" 2>&1)"
    assert_exists "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "unmanaged /etc NM file left untouched on uninstall"
    assert_contains "$out" "Unmanaged file left untouched" "uninstall warns about unmanaged /etc NM file"
}

# 20. Reliable systemd-resolved routing (~.), stub 127.0.0.53 filtering, and exact link restore.
test_resolved_routing_stub_and_restore() {
    local tdir out rc=0
    tdir="$(setup_env res_reliable systemd-resolved)"
    printf 'nameserver 127.0.0.53\n' > "$tdir/root/etc/resolv.conf"
    run_in_env "$tdir" dns set 10.77.0.1 10.77.0.2 >/dev/null
    out="$(run_in_env "$tdir" MOCK_IFACE="wlan0" MOCK_PREV_DNS="192.168.10.1" MOCK_PREV_DOMAINS="home.lan" MOCK_PREV_DR="no" dns on --no-verify 2>&1)"

    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl dns wlan0 10.77.0.1 10.77.0.2" "resolved sets chosen DNS servers"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl domain wlan0 ~." "resolved sets catch-all routing domain ~."
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl default-route wlan0 yes" "resolved enables default-route"

    # Put stub back in resolv.conf and verify status shows REAL upstream servers, not 127.0.0.53
    printf 'nameserver 127.0.0.53\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "10.77.0.1 10.77.0.2" "resolved status shows real upstream servers"
    assert_not_contains "$out" "127.0.0.53" "resolved status hides local stub 127.0.0.53"

    # Off restores exact prior link settings
    : > "$tdir/log/calls.log"
    run_in_env "$tdir" dns off >/dev/null
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert wlan0" "resolved off reverts link"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl dns wlan0 192.168.10.1" "resolved off restores prior DNS"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl domain wlan0 home.lan" "resolved off restores prior domains"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl default-route wlan0 no" "resolved off restores prior default-route"

    # Unguaranteed prior state (PREV_CAPTURED=0) reports honestly and exits non-zero
    printf 'INTERFACE=eth0\nSERVERS=10.77.0.1\nPREV_CAPTURED=0\n' > "$tdir/root/run/dns.resolved.state"
    rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "7" "resolved off exits 7 when exact prior state not captured"
    assert_contains "$out" "could not be guaranteed" "resolved off reports unguaranteed restore honestly"
    assert_contains "$out" "resolvectl revert eth0" "resolved off prints manual recovery command"
}

# 21. Named profiles, mistyped IP rejection, config migration, drift warning, --version, and Bash completion.
test_profiles_drift_version_completion() {
    local tdir out rc=0 comp_file
    tdir="$(setup_env feat_018 openresolv)"
    comp_file="$tdir/home/.local/share/bash-completion/completions/dns"

    # --version / -V match release tag
    out="$(run_in_env "$tdir" dns --version 2>&1)"
    assert_eq "$out" "dns v1.0.2" "dns --version outputs v1.0.2"
    out="$(run_in_env "$tdir" dns -V 2>&1)"
    assert_eq "$out" "dns v1.0.2" "dns -V outputs v1.0.2"

    # Existing SERVERS config migrates cleanly with zero data loss
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.0.0.2 10.0.0.3"\n' > "$tdir/home/.config/dns/config"

    # Valid profile names saved alongside default SERVERS
    out="$(run_in_env "$tdir" dns set work cloudflare 2>&1)"
    assert_contains "$out" "Saved profile 'work'" "saves valid profile 'work' from preset"
    out="$(run_in_env "$tdir" dns set my-lab_2 10.99.0.1 10.99.0.2 2>&1)"
    assert_contains "$out" "Saved profile 'my-lab_2'" "saves valid profile with hyphen and underscore"

    # Default SERVERS preserved intact
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "Saved      : 10.0.0.2 10.0.0.3" "existing default SERVERS preserved after adding profiles"

    # List profiles
    out="$(run_in_env "$tdir" dns profiles 2>&1)"
    assert_contains "$out" "work" "profiles list shows work"
    assert_contains "$out" "my-lab_2" "profiles list shows my-lab_2"

    # Invalid profile names and preset clash rejected with exit 4 (leading '-' rejected as unknown option exit 1)
    for bad in "123abc" "bad.name" "_underscore" "cloudflare" "google" "quad9"; do
        rc=0; run_in_env "$tdir" dns set "$bad" 1.1.1.1 >/dev/null 2>&1 || rc=$?
        assert_eq "$rc" "4" "rejects invalid or clashing profile name '$bad'"
    done
    rc=0; run_in_env "$tdir" dns set -dash 1.1.1.1 >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "1" "rejects leading-dash profile name '-dash' as unknown option"

    # Mistyped IP addresses MUST error, NOT create profiles
    for bad_ip in "999.1.1.1" "01.1.1.1" "2001:db8:::1"; do
        rc=0; run_in_env "$tdir" dns set "$bad_ip" 8.8.8.8 >/dev/null 2>&1 || rc=$?
        assert_eq "$rc" "4" "mistyped IP '$bad_ip' errors instead of creating a profile"
    done
    out="$(run_in_env "$tdir" dns profiles 2>&1)"
    assert_not_contains "$out" "999.1.1.1" "no profile created for mistyped IP"

    # Activate named profile
    out="$(run_in_env "$tdir" dns on work --no-verify 2>&1)"
    assert_contains "$out" "profile: work" "dns on work activates named profile"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns-personal")" "1.1.1.1" "work profile applied 1.1.1.1"

    # Missing profile rejected cleanly
    rc=0; run_in_env "$tdir" dns on missing_prof >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "5" "dns on unknown profile exits 5"

    # Drift detection: matching set (even reordered) -> NO warning
    printf 'nameserver 1.0.0.1\nnameserver 1.1.1.1\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_not_contains "$out" "DNS drift detected" "no false drift warning when servers match in different order"

    # Drift detection: external change -> WARN showing expected and actual (read-only)
    printf 'nameserver 192.168.1.99\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "DNS drift detected" "status warns on DNS drift"
    assert_contains "$out" "1.1.1.1" "drift warning shows expected server"
    assert_contains "$out" "192.168.1.99" "drift warning shows actual server"
    assert_eq "$(cat "$tdir/root/etc/resolv.conf")" "nameserver 192.168.1.99" "drift check is strictly read-only"

    # Remove profile
    out="$(run_in_env "$tdir" dns profiles rm work 2>&1)"
    assert_contains "$out" "Removed profile 'work'" "removes named profile"
    out="$(run_in_env "$tdir" dns profiles 2>&1)"
    assert_not_contains "$out" "work" "removed profile no longer listed"
    assert_contains "$out" "my-lab_2" "other profiles preserved on rm"
    assert_contains "$(cat "$tdir/home/.config/dns/config")" 'SERVERS="10.0.0.2 10.0.0.3"' "default SERVERS preserved on rm"

    # Bash completion install (user-local only, no rc edits) & uninstall
    run_in_env "$tdir" env XDG_DATA_HOME="$tdir/home/.local/share" bash "$INSTALL_SH" >/dev/null
    assert_exists "$comp_file" "install creates user-local Bash completion file"
    assert_absent "$tdir/home/.bashrc" "install does not create or edit .bashrc"
    bash -n "$comp_file" && pass_msg "Bash completion script passes syntax check" || fail_msg "Bash completion syntax check failed"
    run_in_env "$tdir" env XDG_DATA_HOME="$tdir/home/.local/share" dns uninstall >/dev/null
    assert_absent "$comp_file" "uninstall removes Bash completion file"
}

# 22. Regression: strict dig reply check (reject SERVFAIL, REFUSED, empty answer; accept NOERROR with answer).
test_dig_strict_reply_validation() {
    local tdir out rc=0
    tdir="$(setup_env dig_strict openresolv)"
    run_in_env "$tdir" dns set 10.50.0.1 >/dev/null

    cat > "$tdir/bin/dig" <<'EOF'
#!/usr/bin/env bash
case "${MOCK_DIG_MODE:-ok}" in
    servfail)
        printf ';; ->>HEADER<<- opcode: QUERY, status: SERVFAIL, id: 1\n;; flags: qr rd ra; QUERY: 1, ANSWER: 0, AUTHORITY: 0, ADDITIONAL: 0\n'
        exit 0 ;;
    refused)
        printf ';; ->>HEADER<<- opcode: QUERY, status: REFUSED, id: 1\n;; flags: qr rd; QUERY: 1, ANSWER: 0, AUTHORITY: 0, ADDITIONAL: 0\n'
        exit 0 ;;
    empty)
        printf ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1\n;; flags: qr rd ra; QUERY: 1, ANSWER: 0, AUTHORITY: 1, ADDITIONAL: 0\n'
        exit 0 ;;
    ok)
        printf ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1\n;; flags: qr rd ra; QUERY: 1, ANSWER: 1, AUTHORITY: 0, ADDITIONAL: 0\nexample.com.\t300\tIN\tA\t93.184.216.34\n'
        exit 0 ;;
esac
EOF
    chmod +x "$tdir/bin/dig"

    rc=0; run_in_env "$tdir" MOCK_DIG_MODE=servfail dns on >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "8" "dig SERVFAIL with exit 0 fails verification (exit 8)"

    rc=0; run_in_env "$tdir" MOCK_DIG_MODE=refused dns on >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "8" "dig REFUSED with exit 0 fails verification (exit 8)"

    rc=0; run_in_env "$tdir" MOCK_DIG_MODE=empty dns on >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "8" "dig NOERROR with empty answer fails verification (exit 8)"

    rc=0; out="$(run_in_env "$tdir" MOCK_DIG_MODE=ok dns on 2>&1)" || rc=$?
    assert_eq "$rc" "0" "dig NOERROR with answer succeeds (exit 0)"
}

# 23. Regression: dns set and dns on share list_active_backends and leave at most 1 active override.
test_single_active_override_on_set_and_on() {
    local tdir out
    tdir="$(setup_env single_ovr all)"

    # Seed stale NetworkManager override while openresolv is top detected manager
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.2.0.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    run_in_env "$tdir" dns set --no-verify 10.3.0.1 >/dev/null
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "dns set clears stale override from other manager"
    assert_exists "$tdir/root/run/resolvconf/interfaces/dns-personal" "dns set leaves only openresolv override active"
    run_in_env "$tdir" dns off >/dev/null

    # Seed stale systemd-resolved override while openresolv is top detected manager
    printf 'INTERFACE=eth0\nSERVERS=10.4.0.1\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=local\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_absent "$tdir/root/run/dns.resolved.state" "dns on clears stale override from other manager"
    assert_exists "$tdir/root/run/resolvconf/interfaces/dns-personal" "dns on leaves only openresolv override active"
}

# 24. Regression: systemd-resolved status reads LIVE link servers (not saved values) and warns on drift / unreadable.
test_resolved_live_drift_and_unreadable() {
    local tdir out
    tdir="$(setup_env res_live_drift systemd-resolved)"
    printf 'nameserver 127.0.0.53\n' > "$tdir/root/etc/resolv.conf"
    printf 'INTERFACE=wlan0\nSERVERS=10.77.0.1 10.77.0.2\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=local\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"

    # Live link servers differ from saved -> MUST show live and warn about drift
    out="$(run_in_env "$tdir" MOCK_IFACE=wlan0 MOCK_PREV_DNS="192.168.99.1" dns status --fast 2>&1)"
    assert_contains "$out" "192.168.99.1" "resolved status shows live servers instead of saved"
    assert_contains "$out" "DNS drift detected" "resolved status warns on live drift"
    assert_contains "$out" "10.77.0.1 10.77.0.2" "resolved drift warning shows expected servers"

    # Live link servers unreadable -> MUST say so, NOT show saved values as live
    cat > "$tdir/bin/resolvectl" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "status" ]; then exit 0; fi
exit 1
EOF
    chmod +x "$tdir/bin/resolvectl"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "Could not read live DNS servers" "resolved status warns when live servers unreadable"
    assert_not_contains "$out" "Servers    : 10.77.0.1 10.77.0.2" "resolved status never substitutes saved servers as live"
}

# 25. Regression: uninstall uses same resolved_restore_link_state logic as off.
test_uninstall_restores_resolved_prior_settings() {
    local tdir out rc=0
    tdir="$(setup_env uninst_res_restore systemd-resolved)"
    printf 'INTERFACE=wlan0\nSERVERS=10.77.0.1\nPREV_CAPTURED=1\nPREV_DNS=192.168.10.1\nPREV_DOMAINS=home.lan\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"
    out="$(run_in_env "$tdir" dns uninstall 2>&1)" || rc=$?
    assert_eq "$rc" "0" "uninstall exits 0 when exact resolved restore succeeds"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert wlan0" "uninstall reverts resolved link"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl dns wlan0 192.168.10.1" "uninstall restores prior DNS"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl domain wlan0 home.lan" "uninstall restores prior domains"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl default-route wlan0 no" "uninstall restores prior default-route"
    assert_absent "$tdir/root/run/dns.resolved.state" "uninstall removes resolved state file"

    # Uncaptured prior state fails honestly with recovery command (matching off)
    printf 'INTERFACE=eth0\nSERVERS=10.77.0.1\nPREV_CAPTURED=0\n' > "$tdir/root/run/dns.resolved.state"
    rc=0; out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "uninstall exits 1 when exact prior state not captured"
    assert_contains "$out" "could not be guaranteed" "uninstall reports unguaranteed restore honestly"
    assert_contains "$out" "resolvectl revert eth0" "uninstall prints manual recovery command"
}

# 26. Regression: transactional cross-manager switch rollback on apply, lookup, config write, signal, and failed restore.
test_transactional_manager_switch() {
    local tdir out rc=0

    # A. Apply failure during switch from NetworkManager -> openresolv restores NM override
    tdir="$(setup_env tx_apply all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    run_in_env "$tdir" dns set 10.30.0.1 >/dev/null 2>&1 || true
    # Re-seed NM override and force openresolv apply to fail
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.1\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    rm -f "$tdir/root/run/resolvconf/interfaces/dns" "$tdir/root/run/resolvconf/interfaces/dns-personal"
    cat > "$tdir/bin/resolvconf" <<'EOF'
#!/usr/bin/env bash
# openresolv mock
IFACE_DIR="${DNS_ROOT}/run/resolvconf/interfaces"
if [ "${1:-}" = "-l" ]; then [ -f "$IFACE_DIR/$2" ] && cat "$IFACE_DIR/$2"; exit 0; fi
exit 1
EOF
    chmod +x "$tdir/bin/resolvconf"
    rc=0; out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "7" "switch apply failure exits 7"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "switch apply failure restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "10.20.0.1" "switch apply failure restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "switch apply failure leaves no openresolv override"

    # B. Lookup failure during switch from NetworkManager -> openresolv restores NM override
    tdir="$(setup_env tx_lookup all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.2\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    rc=0; out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.30.0.2 2>&1)" || rc=$?
    assert_eq "$rc" "8" "switch lookup failure exits 8"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "switch lookup failure restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "10.20.0.2" "switch lookup failure restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "switch lookup failure removes openresolv override"

    # C. Config write failure during active switch from NetworkManager -> openresolv restores NM override
    tdir="$(setup_env tx_cfg all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.3\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    mkdir -p "$tdir/home/.config/dns"
    printf 'KEEP\n' > "$tdir/victim"
    ln -sf "$tdir/victim" "$tdir/home/.config/dns/config"
    rc=0; out="$(run_in_env "$tdir" dns set --no-verify 10.30.0.3 2>&1)" || rc=$?
    assert_eq "$rc" "10" "switch config write failure exits 10"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "switch config write failure restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "10.20.0.3" "switch config write failure restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "switch config write failure removes openresolv override"

    # D. Signal interruption (SIGTERM) during switch from NetworkManager -> openresolv restores NM override
    tdir="$(setup_env tx_sig all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.4\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
kill -TERM "$PPID" 2>/dev/null || true
exit 0
EOF
    chmod +x "$tdir/bin/sleep"
    rc=0; out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.30.0.4 2>&1)" || rc=$?
    assert_eq "$rc" "9" "switch SIGTERM exits 9"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "switch SIGTERM restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "10.20.0.4" "switch SIGTERM restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "switch SIGTERM removes openresolv override"

    # E. Failed restore during switch reports honestly and prints manual recovery command
    tdir="$(setup_env tx_rb_fail all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.5\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    cat > "$tdir/bin/nmcli" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "-t" ] && [ "${2:-}" = "-f" ] && [ "${3:-}" = "RUNNING" ]; then echo running; exit 0; fi
if [ -f "${DNS_ROOT}/fail_nm_restore" ]; then exit 1; fi
touch "${DNS_ROOT}/fail_nm_restore"
exit 0
EOF
    chmod +x "$tdir/bin/nmcli"
    rc=0; out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.30.0.5 2>&1)" || rc=$?
    assert_eq "$rc" "8" "switch with failed restore exits 8"
    assert_contains "$out" "failed to restore" "failed switch restore reports failure honestly"
    assert_not_contains "$out" "rolled back" "failed switch restore does not falsely claim rolled back"
    assert_contains "$out" "nmcli general reload conf" "failed switch restore prints manual recovery command"
}

# 27. P1 hardening: installer strictness/transaction/manifest, HTTPS-only
# downloads, unknown prior state, journal recovery, unmanaged refusal,
# config locking, honest status, root env-override rejection.
test_p1_hardening() {
    local tdir out rc=0

    # Installer rejects unknown args and --help/--dry-run change nothing
    tdir="$(setup_env p1_installer)"
    rm -f "$tdir/localbin/dns"
    rc=0; out="$(run_in_env "$tdir" bash "$INSTALL_SH" --bogus 2>&1)" || rc=$?
    assert_eq "$rc" "1" "installer rejects unknown argument"
    assert_absent "$tdir/localbin/dns" "installer unknown argument installs nothing"
    out="$(run_in_env "$tdir" bash "$INSTALL_SH" --help 2>&1)"
    assert_contains "$out" "Usage: install" "installer --help prints usage"
    assert_absent "$tdir/localbin/dns" "installer --help installs nothing"
    out="$(run_in_env "$tdir" bash "$INSTALL_SH" --dry-run 2>&1)"
    assert_contains "$out" "[DRY-RUN] Would install" "installer --dry-run prints plan"
    assert_absent "$tdir/localbin/dns" "installer --dry-run installs nothing"

    # Foreign existing dns is never silently overwritten
    printf '#!/usr/bin/env bash\necho foreign\n' > "$tdir/localbin/dns"
    chmod +x "$tdir/localbin/dns"
    rc=0; out="$(run_in_env "$tdir" bash "$INSTALL_SH" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "installer refuses foreign existing dns"
    assert_contains "$(cat "$tdir/localbin/dns")" "foreign" "foreign dns left untouched"

    # Downgrade of a newer managed dns is refused without --force
    printf '#!/usr/bin/env bash\n# dns - minimal test double\nDNS_VERSION="v9.9.9"\n' > "$tdir/localbin/dns"
    chmod +x "$tdir/localbin/dns"
    rc=0; out="$(run_in_env "$tdir" bash "$INSTALL_SH" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "installer refuses downgrade without --force"
    assert_contains "$(cat "$tdir/localbin/dns")" "v9.9.9" "newer dns left untouched on refused downgrade"

    # Custom install locations are remembered via manifest for plain uninstall
    tdir="$(setup_env p1_manifest)"
    rm -f "$tdir/localbin/dns"
    out="$(run_in_env "$tdir" env DNS_BIN_DIR="$tdir/custombin" DNS_COMPLETION_FILE="$tdir/customcomp/dns" bash "$INSTALL_SH" 2>&1)"
    assert_exists "$tdir/custombin/dns" "custom-bin install creates binary"
    assert_exists "$tdir/customcomp/dns" "custom completion install creates completion"
    assert_contains "$(cat "$tdir/home/.local/share/dns/install-manifest")" "BIN_FILE=$tdir/custombin/dns" "manifest records custom binary"
    out="$(run_in_env "$tdir" "$tdir/custombin/dns" uninstall 2>&1)"
    assert_absent "$tdir/custombin/dns" "plain uninstall removes custom binary via manifest"
    assert_absent "$tdir/customcomp/dns" "plain uninstall removes custom completion via manifest"
    assert_absent "$tdir/home/.local/share/dns/install-manifest" "plain uninstall removes manifest"

    # Non-HTTPS base URL is refused before any download
    tdir="$(setup_env p1_https)"
    cat > "$tdir/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo Linux
EOF
    chmod +x "$tdir/bin/uname"
    rc=0; out="$(run_in_env "$tdir" DNS_BASE_URL="http://mirror.example/dnsctl" bash -s < "$INSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "remote install refuses non-HTTPS base URL"
    assert_contains "$out" "non-HTTPS" "remote install explains HTTPS refusal"

    # Unknown prior state (managed NM drop-in with no servers) aborts pre-mutation
    tdir="$(setup_env p1_unknown all)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=\n' > "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf"
    rc=0; out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "10" "unknown prior state aborts with exit 10"
    assert_contains "$out" "unknown/unparseable" "unknown prior state is reported honestly"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf" "unknown prior override is not destroyed"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "unknown prior state prevents new override"
    rm -f "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf"

    # Journal blocks new mutations and `dns recover` restores prior state
    printf 'nameserver 10.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns-personal"
    mkdir -p "$tdir/root/run/dnsctl"
    printf 'MANAGED_BY=dnsctl\nSTATE=applying\nBACKEND=openresolv\nTARGET_SERVERS=10.1.1.1\nPREV_ACTIVE=0\nPREV_SERVERS=\n' > "$tdir/root/run/dnsctl/dns.journal"
    rc=0; out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "10" "journal blocks new mutation with exit 10"
    assert_contains "$out" "dns recover" "journal refusal points at dns recover"
    out="$(run_in_env "$tdir" dns recover 2>&1)"
    assert_contains "$out" "Recovery complete" "dns recover restores prior state"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns-personal" "dns recover removes interrupted override"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "dns recover clears journal"
    out="$(run_in_env "$tdir" dns recover 2>&1)"
    assert_contains "$out" "nothing to recover" "dns recover is idempotent without journal"

    # Unmanaged NM drop-in at the new name is refused and untouched
    tdir="$(setup_env p1_unmanaged_nm NetworkManager)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    printf '[global-dns-domain-*]\nservers=6.6.6.6\n' > "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf"
    rc=0; out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "7" "unmanaged NM drop-in refusal exits 7"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "6.6.6.6" "unmanaged NM drop-in left untouched"

    # Config-only mutation respects the config lock
    tdir="$(setup_env p1_cfg_lock openresolv)"
    run_in_env "$tdir" dns set work 1.1.1.1 >/dev/null
    (
        flock -x 9
        sleep 1
    ) 9<"$tdir/home/.config/dns" &
    local holder=$!
    sleep 0.1
    rc=0; out="$(run_in_env "$tdir" dns profiles rm work 2>&1)" || rc=$?
    kill "$holder" 2>/dev/null || true
    wait "$holder" 2>/dev/null || true
    assert_eq "$rc" "6" "profile removal exits 6 when config is locked"
    assert_contains "$(cat "$tdir/home/.config/dns/config")" "PROFILE_work" "locked profile removal changes nothing"

    # Status never substitutes expected servers for unreadable live servers
    tdir="$(setup_env p1_status_honest openresolv)"
    printf 'nameserver 10.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns-personal"
    printf '# no nameservers here\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "Could not read live DNS servers" "status warns when live servers unreadable"
    assert_not_contains "$out" "Servers    : 10.1.1.1" "status does not substitute expected as live"

    # As root outside test mode, out-of-Home config override is ignored
    tdir="$(setup_env p1_root_env openresolv)"
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.2.2.2"\n' > "$tdir/home/.config/dns/config"
    out="$(env HOME="$tdir/home" DNS_CONFIG_DIR="/tmp/evil-dns-config" MOCK_UID=0 \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns status --fast 2>&1)"
    assert_contains "$out" "Config     : $tdir/home/.config/dns/config" "root ignores out-of-Home DNS_CONFIG_DIR"
}

# Regression tests for the six post-P1 review findings. Each destructive case
# uses a sentinel inside the mock sandbox only.
test_review_fixes() {
    local tdir out rc=0

    # 1. Symlinked config/system lock files must never be followed/truncated.
    tdir="$(setup_env review_lock_symlink openresolv)"
    mkdir -p "$tdir/home/.config/dns"
    printf 'SENTINEL-CONFIG-LOCK\n' > "$tdir/sentinel-config-lock"
    chmod 640 "$tdir/sentinel-config-lock"
    ln -s "$tdir/sentinel-config-lock" "$tdir/home/.config/dns/.lock"
    out="$(run_in_env "$tdir" dns set work 1.1.1.1 2>&1)"
    assert_eq "$(cat "$tdir/sentinel-config-lock")" "SENTINEL-CONFIG-LOCK" "symlinked config .lock target is not truncated"
    assert_eq "$(stat -c %a "$tdir/sentinel-config-lock")" "640" "symlinked config .lock target mode is unchanged"
    printf 'SENTINEL-SYSTEM-LOCK\n' > "$tdir/sentinel-system-lock"
    chmod 640 "$tdir/sentinel-system-lock"
    ln -s "$tdir/sentinel-system-lock" "$tdir/root/run/dns.lock"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_eq "$(cat "$tdir/sentinel-system-lock")" "SENTINEL-SYSTEM-LOCK" "symlinked system lock target is not truncated"
    assert_eq "$(stat -c %a "$tdir/sentinel-system-lock")" "640" "symlinked system lock target mode is unchanged"

    # 2a. Manifest path escaping Home via .. must not be deleted by uninstall.
    tdir="$(setup_env review_manifest_dotdot openresolv)"
    mkdir -p "$tdir/home/.local/share/dns" "$tdir/home/.config/dns"
    printf '# dns - sentinel outside home\n' > "$tdir/outside-bin"
    printf 'MANAGED_BY=dnsctl\nBIN_FILE=%s/home/../outside-bin\nCOMPLETION_FILE=%s/home/.local/share/dns/completion\nCONFIG_DIR=%s/home/.config/dns\nCONFIG_FILE=%s/home/.config/dns/config\n' \
        "$tdir" "$tdir" "$tdir" "$tdir" > "$tdir/home/.local/share/dns/install-manifest"
    out="$(run_in_env "$tdir" dns uninstall 2>&1)"
    assert_exists "$tdir/outside-bin" "manifest .. path outside Home survives uninstall"
    assert_contains "$(cat "$tdir/outside-bin")" "sentinel outside home" "manifest .. sentinel content unchanged"

    # 2b. Manifest path escaping Home via a symlinked component must not be deleted.
    tdir="$(setup_env review_manifest_symlink openresolv)"
    mkdir -p "$tdir/home/.local/share/dns" "$tdir/home/.config/dns" "$tdir/outside-dir"
    printf '# dns - sentinel behind symlink\n' > "$tdir/outside-dir/sentinel-bin"
    ln -s "$tdir/outside-dir" "$tdir/home/linkdir"
    printf 'MANAGED_BY=dnsctl\nBIN_FILE=%s/home/linkdir/sentinel-bin\nCOMPLETION_FILE=%s/home/.local/share/dns/completion\nCONFIG_DIR=%s/home/.config/dns\nCONFIG_FILE=%s/home/.config/dns/config\n' \
        "$tdir" "$tdir" "$tdir" "$tdir" > "$tdir/home/.local/share/dns/install-manifest"
    out="$(run_in_env "$tdir" dns uninstall 2>&1)"
    assert_exists "$tdir/outside-dir/sentinel-bin" "manifest symlink-escape path survives uninstall"

    # 2c. DNS_CONFIG_DIR escaping Home via .. is ignored for root outside test mode.
    tdir="$(setup_env review_config_dotdot openresolv)"
    mkdir -p "$tdir/home/.config/dns" "$tdir/evil"
    printf 'SERVERS="10.2.2.2"\n' > "$tdir/home/.config/dns/config"
    printf 'SERVERS="6.6.6.6"\n' > "$tdir/evil/config"
    out="$(env HOME="$tdir/home" DNS_CONFIG_DIR="$tdir/home/../evil" MOCK_UID=0 \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns status --fast 2>&1)"
    assert_contains "$out" "Config     : $tdir/home/.config/dns/config" "root ignores DNS_CONFIG_DIR escaping Home via .."
    out="$(env HOME="$tdir/home" XDG_CONFIG_HOME="$tdir/home/../evilxdg" MOCK_UID=0 \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns status --fast 2>&1)"
    assert_contains "$out" "Config     : $tdir/home/.config/dns/config" "root ignores XDG_CONFIG_HOME escaping Home via .."

    # 3. SHA256SUMS with only the dns entry: values must not shift.
    tdir="$(setup_env review_checksums)"
    cat > "$tdir/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo Linux
EOF
    cat > "$tdir/bin/curl" <<EOF
#!/usr/bin/env bash
set -euo pipefail
url=""; out=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        -o) out="\$2"; shift 2 ;;
        --proto|--proto-redir|--connect-timeout|--max-time|--max-filesize) shift 2 ;;
        -*) shift ;;
        *) url="\$1"; shift ;;
    esac
done
case "\$url" in
    */SHA256SUMS) cp "$tdir/sums" "\$out" ;;
    */linux/install.sh) cp "$INSTALL_SH" "\$out" ;;
    */linux/bin/dns) cp "$DNS_BIN" "\$out" ;;
    *) exit 22 ;;
esac
EOF
    chmod +x "$tdir/bin/uname" "$tdir/bin/curl"
    # Uninstall: wrong dns hash must be checked against dns (not shifted away).
    printf '%s  linux/bin/dns\n' "0000000000000000000000000000000000000000000000000000000000000000" > "$tdir/sums"
    rc=0; out="$(run_in_env "$tdir" bash -s -- --dry-run < "$UNINSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "uninstall refuses dns checksum mismatch from dns-only SHA256SUMS"
    assert_contains "$out" "Checksum mismatch" "uninstall reports checksum mismatch instead of silently skipping"
    # Install: missing installer entry must fail closed, naming the missing entry.
    printf '%s  linux/bin/dns\n' "$(sha256sum "$DNS_BIN" | awk '{print $1}')" > "$tdir/sums"
    rc=0; out="$(run_in_env "$tdir" bash -s < "$INSTALL_ROOT" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "install fails when SHA256SUMS lacks installer entry"
    assert_contains "$out" "missing an entry for linux/install.sh" "install names the missing SHA256SUMS entry"

    # 4. Signal mid-off: journaled, honest, and prior override restored.
    tdir="$(setup_env review_off_signal openresolv)"
    run_in_env "$tdir" dns set 10.1.1.1 >/dev/null
    run_in_env "$tdir" dns on --no-verify >/dev/null
    cat > "$tdir/bin/resolvconf" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
IFACE_DIR="${DNS_ROOT}/run/resolvconf/interfaces"
mkdir -p "$IFACE_DIR"
case "${1:-}" in
    -l) [ -f "$IFACE_DIR/$2" ] && cat "$IFACE_DIR/$2"; exit 0 ;;
esac
while [ $# -gt 0 ]; do
    case "$1" in
        -a) cat > "$IFACE_DIR/$2"; exit 0 ;;
        -d)
            rm -f "$IFACE_DIR/$2"
            if [ ! -f "${DNS_ROOT}/signalled" ]; then
                touch "${DNS_ROOT}/signalled"
                kill -TERM "$PPID" 2>/dev/null || true
            fi
            exit 0 ;;
        *) shift ;;
    esac
done
EOF
    chmod +x "$tdir/bin/resolvconf"
    rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "SIGTERM mid-off exits 9"
    assert_not_contains "$out" "nothing changed" "SIGTERM mid-off does not claim nothing changed"
    assert_contains "$out" "previous DNS restored" "SIGTERM mid-off restores prior DNS"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.1.1" "SIGTERM mid-off leaves prior override in place"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "SIGTERM mid-off clears journal after rollback"

    # 5. Journal wording must not claim reboot/power-loss survival.
    local docs_text
    docs_text="$(cat "$ROOT_REPO_DIR/README.md" "$ROOT_REPO_DIR/README.fa.md" "$ROOT_REPO_DIR/docs/linux.md" "$ROOT_REPO_DIR/docs/linux.fa.md" "$DNS_BIN")"
    assert_not_contains "$docs_text" "power loss" "docs/code do not claim journal survives power loss"
    assert_not_contains "$docs_text" "After a crash" "README does not claim recovery after a crash without qualification"
    assert_contains "$docs_text" "does not survive a reboot" "docs state journal does not survive a reboot"

    # 6. Single log_ok for old /etc drop-in removal (both branches log via it).
    assert_eq "$(grep -c 'log_ok "Removed old managed NetworkManager drop-in' "$DNS_BIN")" "1" "old drop-in removal has a single log_ok"
}

# --- Helpers for the third review round -------------------------------------
content_or_absent() {
    if [ -f "$1" ]; then cat "$1"; else printf 'ABSENT'; fi
}

seed_openresolv_override() {
    printf 'nameserver %s\n' "$2" > "$1/root/run/resolvconf/interfaces/dns-personal"
}

seed_nm_override() {
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=%s\n' "$2" \
        > "$1/root/run/NetworkManager/conf.d/99-dnsctl.conf"
}

seed_resolved_override() {
    printf 'MANAGED_BY=dnsctl\nINTERFACE=eth0\nSERVERS=%s\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=corp.local\nPREV_DEFAULT_ROUTE=no\n' "$2" \
        > "$1/root/run/dns.resolved.state"
}

# Mocks that deliver SIGTERM to the dns process during a chosen removal:
# MOCK_TERM_ON_RC_DELETE=<iface>, MOCK_TERM_ON_NM_RELOAD=1,
# MOCK_TERM_ON_RESOLVED_REVERT=1. The removal itself completes first, which
# is the hardest interleaving: state changed, bookkeeping not yet recorded.
install_signal_mocks() {
    local tdir="$1"
    cat > "$tdir/bin/resolvconf" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
IFACE_DIR="${DNS_ROOT}/run/resolvconf/interfaces"
mkdir -p "$IFACE_DIR"
while [ $# -gt 0 ]; do
    case "$1" in
        -a) cat > "$IFACE_DIR/$2"; exit 0 ;;
        -d)
            rm -f "$IFACE_DIR/$2"
            if [ "${MOCK_TERM_ON_RC_DELETE:-}" = "$2" ] && [ ! -f "${DNS_ROOT}/signalled-rc" ]; then
                touch "${DNS_ROOT}/signalled-rc"
                kill -TERM "$PPID" 2>/dev/null || true
            fi
            exit 0 ;;
        -l) [ -f "$IFACE_DIR/$2" ] && cat "$IFACE_DIR/$2"; exit 0 ;;
        *) shift ;;
    esac
done
EOF
    cat > "$tdir/bin/nmcli" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = "-t" ] && [ "${2:-}" = "-f" ] && [ "${3:-}" = "RUNNING" ]; then
    echo running; exit 0
fi
if [ "${1:-}" = "general" ] && [ "${2:-}" = "reload" ]; then
    if [ "${MOCK_TERM_ON_NM_RELOAD:-0}" = "1" ] && [ ! -f "${DNS_ROOT}/signalled-nm" ]; then
        touch "${DNS_ROOT}/signalled-nm"
        kill -TERM "$PPID" 2>/dev/null || true
    fi
    exit 0
fi
exit 0
EOF
    cat > "$tdir/bin/resolvectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
    status) exit 0 ;;
    dns)
        if [ $# -eq 2 ]; then
            printf 'Link 2 (%s): 192.168.1.1\n' "$2"
        elif [ $# -gt 2 ]; then
            shift; iface="$1"; shift
            { for s in "$@"; do printf 'nameserver %s\n' "$s"; done; } > "${DNS_ROOT}/etc/resolv.conf"
        fi ;;
    domain)
        [ $# -eq 2 ] && printf 'Link 2 (%s): corp.local\n' "$2" ;;
    default-route)
        [ $# -eq 2 ] && printf 'Link 2 (%s): no\n' "$2" ;;
    revert)
        printf 'nameserver 192.168.1.1\n' > "${DNS_ROOT}/etc/resolv.conf"
        if [ "${MOCK_TERM_ON_RESOLVED_REVERT:-0}" = "1" ] && [ ! -f "${DNS_ROOT}/signalled-resolved" ]; then
            touch "${DNS_ROOT}/signalled-resolved"
            kill -TERM "$PPID" 2>/dev/null || true
        fi ;;
    query) exit 0 ;;
esac
exit 0
EOF
    chmod +x "$tdir/bin/resolvconf" "$tdir/bin/nmcli" "$tdir/bin/resolvectl"
}

# Regression tests for the third review round: signal during override
# removal, dns off as escape hatch for corrupt overrides, dedicated lock
# directory, and the literal-newline printf.
test_review_round3() {
    local tdir out rc=0

    # 1a. dns off, ONE override, TERM during its removal (each manager).
    tdir="$(setup_env r3_off_one_rc all)"
    install_signal_mocks "$tdir"
    seed_openresolv_override "$tdir" "10.1.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_RC_DELETE=dns-personal dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "off one-override TERM during openresolv removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.0.1" "off one-override TERM restores openresolv servers"
    assert_contains "$out" "previous DNS restored" "off one-override TERM honestly reports restoration"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "off one-override TERM clears journal after verified rollback"

    tdir="$(setup_env r3_off_one_nm all)"
    install_signal_mocks "$tdir"
    seed_nm_override "$tdir" "10.2.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_NM_RELOAD=1 dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "off one-override TERM during NM removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "off one-override TERM restores NM servers"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "off one-override NM TERM clears journal after verified rollback"

    tdir="$(setup_env r3_off_one_resolved all)"
    install_signal_mocks "$tdir"
    seed_resolved_override "$tdir" "10.3.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_RESOLVED_REVERT=1 dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "off one-override TERM during resolved removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/dns.resolved.state")" "SERVERS=10.3.0.1" "off one-override TERM restores resolved servers"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "off one-override resolved TERM clears journal after verified rollback"

    # 1b. dns off, TWO overrides, TERM during EACH removal.
    tdir="$(setup_env r3_off_two_first all)"
    install_signal_mocks "$tdir"
    seed_openresolv_override "$tdir" "10.1.0.1"
    seed_nm_override "$tdir" "10.2.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_RC_DELETE=dns-personal dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "off two-override TERM during first removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.0.1" "off two-override TERM first removal restores openresolv servers"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "off two-override TERM first removal keeps NM servers"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "off two-override TERM first removal clears journal"

    tdir="$(setup_env r3_off_two_second all)"
    install_signal_mocks "$tdir"
    seed_openresolv_override "$tdir" "10.1.0.1"
    seed_nm_override "$tdir" "10.2.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_NM_RELOAD=1 dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "off two-override TERM during second removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.0.1" "off two-override TERM second removal restores openresolv servers"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "off two-override TERM second removal restores NM servers (not openresolv's)"
    assert_contains "$out" "previous DNS restored" "off two-override TERM second removal honestly reports restoration"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "off two-override TERM second removal clears journal only after verified rollback"

    tdir="$(setup_env r3_off_two_resolved all)"
    install_signal_mocks "$tdir"
    seed_nm_override "$tdir" "10.2.0.1"
    seed_resolved_override "$tdir" "10.3.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_RESOLVED_REVERT=1 dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "off NM+resolved TERM during resolved removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "off NM+resolved TERM restores NM servers"
    assert_contains "$(content_or_absent "$tdir/root/run/dns.resolved.state")" "SERVERS=10.3.0.1" "off NM+resolved TERM restores resolved servers (not NM's)"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "off NM+resolved TERM clears journal after verified rollback"

    # 1c. dns on manager switch, TERM during EACH other-manager removal.
    tdir="$(setup_env r3_switch_nm all)"
    install_signal_mocks "$tdir"
    run_in_env "$tdir" dns set 10.9.0.1 >/dev/null
    seed_nm_override "$tdir" "10.2.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_NM_RELOAD=1 dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "9" "switch TERM during NM removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "switch TERM during NM removal restores NM override"
    assert_eq "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "ABSENT" "switch TERM during NM removal leaves no openresolv override"
    assert_contains "$out" "previous DNS restored" "switch TERM during NM removal honestly reports restoration"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "switch TERM during NM removal clears journal after verified rollback"

    tdir="$(setup_env r3_switch_two_nm all)"
    install_signal_mocks "$tdir"
    run_in_env "$tdir" dns set 10.9.0.1 >/dev/null
    seed_nm_override "$tdir" "10.2.0.1"
    seed_resolved_override "$tdir" "10.3.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_NM_RELOAD=1 dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "9" "switch NM+resolved TERM during NM removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "switch NM+resolved TERM at NM restores NM servers"
    assert_contains "$(content_or_absent "$tdir/root/run/dns.resolved.state")" "SERVERS=10.3.0.1" "switch NM+resolved TERM at NM keeps resolved servers"
    assert_eq "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "ABSENT" "switch NM+resolved TERM at NM leaves no openresolv override"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "switch NM+resolved TERM at NM clears journal after verified rollback"

    tdir="$(setup_env r3_switch_two_resolved all)"
    install_signal_mocks "$tdir"
    run_in_env "$tdir" dns set 10.9.0.1 >/dev/null
    seed_nm_override "$tdir" "10.2.0.1"
    seed_resolved_override "$tdir" "10.3.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_RESOLVED_REVERT=1 dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "9" "switch NM+resolved TERM during resolved removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "switch NM+resolved TERM at resolved restores NM servers"
    assert_contains "$(content_or_absent "$tdir/root/run/dns.resolved.state")" "SERVERS=10.3.0.1" "switch NM+resolved TERM at resolved restores resolved servers"
    assert_eq "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "ABSENT" "switch NM+resolved TERM at resolved leaves no openresolv override"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "switch NM+resolved TERM at resolved clears journal after verified rollback"

    tdir="$(setup_env r3_switch_target_active all)"
    install_signal_mocks "$tdir"
    run_in_env "$tdir" dns set 10.9.0.1 >/dev/null
    seed_openresolv_override "$tdir" "10.1.0.1"
    seed_nm_override "$tdir" "10.2.0.1"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_NM_RELOAD=1 dns on --no-verify 2>&1)" || rc=$?
    assert_eq "$rc" "9" "switch target-active TERM during NM removal exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.0.1" "switch target-active TERM keeps prior openresolv servers"
    assert_contains "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "servers=10.2.0.1" "switch target-active TERM restores NM servers (not openresolv's)"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "switch target-active TERM clears journal after verified rollback"

    # 2a. dns off removes a corrupt/unparseable managed override (escape hatch).
    tdir="$(setup_env r3_off_corrupt_nm all)"
    seed_nm_override "$tdir" "garbage"
    rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "0" "off removes corrupt NM override instead of exiting 10"
    assert_contains "$out" "cannot be restored" "off warns corrupt NM override cannot be restored on rollback"
    assert_eq "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "ABSENT" "off corrupt NM override is gone"

    tdir="$(setup_env r3_off_corrupt_rc all)"
    seed_openresolv_override "$tdir" "garbage"
    rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "0" "off removes corrupt openresolv override instead of exiting 10"
    assert_contains "$out" "cannot be restored" "off warns corrupt openresolv override cannot be restored on rollback"
    assert_eq "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "ABSENT" "off corrupt openresolv override is gone"

    # 2b. Interrupted off with an unrestorable entry: restorable managers are
    # restored, the unrestorable one is honestly reported as lost.
    tdir="$(setup_env r3_off_corrupt_signal all)"
    install_signal_mocks "$tdir"
    seed_openresolv_override "$tdir" "10.1.0.1"
    seed_nm_override "$tdir" "garbage"
    rc=0; out="$(run_in_env "$tdir" MOCK_TERM_ON_NM_RELOAD=1 dns off 2>&1)" || rc=$?
    assert_eq "$rc" "9" "interrupted off with corrupt override exits 9"
    assert_contains "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.0.1" "interrupted off restores the restorable openresolv override"
    assert_eq "$(content_or_absent "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf")" "ABSENT" "interrupted off corrupt NM override stays removed"
    assert_contains "$out" "could not be restored" "interrupted off honestly reports unrestorable entry"
    assert_not_contains "$out" "previous DNS restored" "interrupted off does not claim full restoration"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "interrupted off clears journal once unrestorable loss is reported"

    # 2c. recover with an unrestorable journal entry reports it honestly.
    tdir="$(setup_env r3_recover_unrestorable all)"
    mkdir -p "$tdir/root/run/dnsctl"
    printf 'MANAGED_BY=dnsctl\nSTATE=off\nBACKEND=openresolv\nTARGET_SERVERS=\nPREV_ACTIVE=1\nPREV_SERVERS=10.1.0.1\nSNAPSHOT_MGRS=openresolv NetworkManager\nPREV_MGR_openresolv=10.1.0.1\nPREV_MGR_NetworkManager=garbage\nUNRESTORABLE=NetworkManager\nSWITCH_REMOVED=openresolv NetworkManager\n' \
        > "$tdir/root/run/dnsctl/dns.journal"
    rc=0; out="$(run_in_env "$tdir" dns recover 2>&1)" || rc=$?
    assert_eq "$rc" "7" "recover with unrestorable entry exits 7 (partial)"
    assert_contains "$(content_or_absent "$tdir/root/run/resolvconf/interfaces/dns-personal")" "10.1.0.1" "recover restores restorable manager from journal"
    assert_contains "$out" "could not be restored" "recover honestly reports unrestorable entry"
    assert_not_contains "$out" "Recovery complete: previous DNS restored" "recover does not claim full restoration with unrestorable entry"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "recover clears journal after reporting unrestorable loss"

    # 3a. Dedicated lock directory is created mode 0700.
    tdir="$(setup_env r3_lock_dir all)"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_exists "$tdir/root/run/dnsctl" "dedicated runtime lock directory is created"
    assert_eq "$(stat -c %a "$tdir/root/run/dnsctl" 2>/dev/null || echo missing)" "700" "dedicated lock directory has mode 0700"

    # 3b. Pre-planted symlink at the lock directory path is refused.
    tdir="$(setup_env r3_lock_symlink all)"
    mkdir -p "$tdir/sentinel-dir"
    printf 'SENTINEL\n' > "$tdir/sentinel-dir/keep"
    ln -s "$tdir/sentinel-dir" "$tdir/root/run/dnsctl"
    rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
    assert_eq "$rc" "10" "symlinked lock directory is refused with exit 10"
    assert_contains "$out" "symlink" "symlinked lock directory refusal is explained"
    assert_eq "$(cat "$tdir/sentinel-dir/keep")" "SENTINEL" "symlinked lock directory target is untouched"
    if [ -L "$tdir/root/run/dnsctl" ]; then pass_msg "symlinked lock directory is left as a symlink"; else fail_msg "symlinked lock directory is left as a symlink"; fi

    # 3c. Pre-existing lock directory with loose mode is tightened to 0700.
    tdir="$(setup_env r3_lock_mode all)"
    mkdir -p "$tdir/root/run/dnsctl"
    chmod 755 "$tdir/root/run/dnsctl"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_eq "$(stat -c %a "$tdir/root/run/dnsctl" 2>/dev/null || echo missing)" "700" "loose lock directory mode is tightened to 0700"

    # 3d. Lock directory owned by someone else is refused.
    tdir="$(setup_env r3_lock_owner all)"
    mkdir -p "$tdir/root/run/dnsctl"
    chmod 700 "$tdir/root/run/dnsctl"
    if chown 65534 "$tdir/root/run/dnsctl" 2>/dev/null; then
        rc=0; out="$(run_in_env "$tdir" dns off 2>&1)" || rc=$?
        assert_eq "$rc" "10" "wrong-owner lock directory is refused with exit 10"
        assert_contains "$out" "owned" "wrong-owner lock directory refusal is explained"
    else
        pass_msg "wrong-owner lock directory test skipped (cannot chown)"
        pass_msg "wrong-owner lock directory refusal explanation skipped"
    fi

    # 3e. Lock contention on the dedicated directory still blocks mutations.
    tdir="$(setup_env r3_lock_contention all)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    mkdir -p "$tdir/root/run/dnsctl"
    (
        flock -x 9
        sleep 1
    ) 9<"$tdir/root/run/dnsctl" &
    local holder=$!
    sleep 0.1
    rc=0; out="$(run_in_env "$tdir" dns on --no-verify 2>&1)" || rc=$?
    kill "$holder" 2>/dev/null || true
    wait "$holder" 2>/dev/null || true
    assert_eq "$rc" "6" "dedicated lock directory contention exits 6"
    assert_contains "$out" "Another dns command is already running" "dedicated lock contention message is clear"

    # 4. No literal newline inside a printf format in cmd_off.
    assert_eq "$(grep -c "printf '\[INFO\] Manual recovery commands:$" "$DNS_BIN")" "0" "cmd_off printf uses literal \\n escape, not a real newline"
}

# 30. Regression (VM round 2): drift vs saved config/profiles, lock-fd
# inheritance by orphan probe children, uninstall --dry-run directory wording.
test_vm_round2_fixes() {
    local tdir out rc=0 pid i
    # --- Drift: editing the override itself must warn (VM finding) ---
    tdir="$(setup_env vm2_status NetworkManager)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    run_in_env "$tdir" dns set work 9.9.9.9 >/dev/null
    run_in_env "$tdir" dns on --no-verify >/dev/null
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_not_contains "$out" "DNS drift detected" "no drift warning when active matches saved default"
    sed -i 's/^servers=.*/servers=8.8.8.8/' "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf"
    printf 'nameserver 8.8.8.8\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "DNS drift detected" "edited override servers trigger drift warning"
    assert_contains "$out" "8.8.8.8" "drift warning shows actual edited server"
    assert_contains "$out" "1.1.1.1" "drift warning shows saved default candidate"
    assert_contains "$out" "9.9.9.9" "drift warning shows saved profile candidate"
    # Active profile matching a saved profile must not false-alarm.
    run_in_env "$tdir" dns off >/dev/null
    run_in_env "$tdir" dns on work --no-verify >/dev/null
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_not_contains "$out" "DNS drift detected" "no drift warning when active matches a saved profile"
    # resolv.conf diverging from the override still warns.
    printf 'nameserver 192.168.1.99\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "DNS drift detected" "resolv.conf divergence from override still warns"
    # Override active with no saved config at all: visible via Saved: none,
    # but no drift claim (may belong to another user / legacy state).
    tdir="$(setup_env vm2_noconfig NetworkManager)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=8.8.8.8\n' \
        > "$tdir/root/run/NetworkManager/conf.d/99-dnsctl.conf"
    printf 'nameserver 8.8.8.8\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_contains "$out" "Saved      : none" "no-config status shows Saved none"
    assert_not_contains "$out" "DNS drift detected" "no drift warning when no saved config exists"

    # --- Lock fds must not be inherited by probe children (VM finding) ---
    tdir="$(setup_env vm2_lock_inherit NetworkManager)"
    cat > "$tdir/bin/dig" <<'EOF'
#!/usr/bin/env bash
printf 'ready\n' > "${DNS_ROOT}/dig-ready"
exec /usr/bin/sleep 5
EOF
    chmod +x "$tdir/bin/dig"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    ( exec env HOME="$tdir/home" DNS_TEST_MODE=1 DNS_ROOT="$tdir/root" \
        DNS_BIN_DIR="$tdir/localbin" DNS_CONFIG_DIR="$tdir/home/.config/dns" \
        MOCK_LOG="$tdir/log/calls.log" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns on ) >"$tdir/log/on.log" 2>&1 &
    pid=$!
    for i in $(seq 1 50); do [ -e "$tdir/root/dig-ready" ] && break; sleep 0.1; done
    assert_exists "$tdir/root/dig-ready" "verify probe child started before kill -9"
    kill -9 "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    assert_exists "$tdir/root/run/dnsctl/dns.journal" "journal remains after kill -9 during verify"
    rc=0; out="$(run_in_env "$tdir" dns recover 2>&1)" || rc=$?
    assert_eq "$rc" "0" "recover immediately after kill -9 is not blocked by orphan probe child"
    assert_not_contains "$out" "already running" "recover after kill -9 does not claim another command is running"
    assert_absent "$tdir/root/run/dnsctl/dns.journal" "recover after kill -9 clears journal"
    assert_eq "$(cat "$tdir/root/etc/resolv.conf")" "nameserver 192.168.1.1" "recover after kill -9 restores baseline resolv.conf"

    # --- uninstall --dry-run directory wording ---
    tdir="$(setup_env vm2_dryrun_dir NetworkManager)"
    run_in_env "$tdir" dns set 1.1.1.1 >/dev/null
    out="$(run_in_env "$tdir" dns uninstall --dry-run 2>&1)"
    assert_contains "$out" "Would remove empty directory $tdir/home/.config/dns" "dry-run says config dir will be removed when only config is inside"
    assert_not_contains "$out" "contains unrelated files" "dry-run does not claim unrelated files when only config is inside"
    touch "$tdir/home/.config/dns/unrelated.txt"
    out="$(run_in_env "$tdir" dns uninstall --dry-run 2>&1)"
    assert_contains "$out" "Would keep non-empty directory" "dry-run keeps config dir with a truly unrelated file"
}


test_install_single_command_no_legacy
test_cli_surface_and_unset_refusal
test_home_first_and_validation
test_sudo_user_home_resolution
test_backends_and_rollback
test_lock_contention
test_uninstall_complete_and_missing_binary
test_uninstall_honest_failure
test_root_launchers
test_uninstall_parity
test_signal_rollback
test_resolved_interface_switch
test_malformed_config_recovery
test_cross_manager_override_handling
test_sudo_env_allowlist
test_direct_dig_lookup_and_timeout
test_honest_signal_messages
test_nm_ephemeral_and_etc_migration
test_resolved_routing_stub_and_restore
test_profiles_drift_version_completion
test_dig_strict_reply_validation
test_single_active_override_on_set_and_on
test_resolved_live_drift_and_unreadable
test_uninstall_restores_resolved_prior_settings
test_transactional_manager_switch
test_p1_hardening
test_review_fixes
test_review_round3
test_vm_round2_fixes

printf '\nSummary: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
