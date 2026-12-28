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
    DROPIN="${DNS_ROOT}/run/NetworkManager/conf.d/99-dns.conf"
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
        DNS_ROOT="$tdir/root" \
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
    assert_contains "$out" "dns <on|off|set|status|presets|profiles|completion|uninstall|help>" "help shows unified dns commands"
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
    env HOME="$u2" DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" dns set 192.168.50.53 >/dev/null
    out="$(env HOME="$u2" DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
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
    out="$(env HOME="$sp_home" DNS_ROOT="$tdir_sp/root" DNS_BIN_DIR="$sp_home/.local/bin" \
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
        DNS_ROOT="$tdir/root" MOCK_LOG="$tdir/log/calls.log" \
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
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns")" "10.1.1.1" "rollback preserves prior openresolv IP"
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
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns")" "10.2.2.2" "write failure rolls back openresolv IP"
    assert_eq "$(cat "$victim_act")" "KEEP" "active symlink victim file untouched"
    rm -f "$tdir/home/.config/dns/config"
    mv "$tdir/home/.config/dns/config.saved" "$tdir/home/.config/dns/config"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_contains "$out" "Custom DNS disabled" "openresolv disabled cleanly"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "openresolv interface removed"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_contains "$out" "[SKIP] Custom DNS is already off" "dns off is idempotent"

    # NetworkManager
    tdir="$(setup_env be_nm NetworkManager)"
    run_in_env "$tdir" dns set 2001:4860:4860::8888 8.8.8.8 >/dev/null
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_contains "$out" "Manager: NetworkManager" "NM backend enabled"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "NM drop-in created under /run"
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "NM drop-in NOT created under /etc"
    assert_contains "$out" "skipped (--no-verify)" "output notes skipped verification"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "NM drop-in removed on off"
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
    mkdir -p "$tdir/root/run"
    (
        flock -x 9
        sleep 1
    ) 9>"$tdir/root/run/dns.lock" &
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
        "$tdir/root/run/dns.lock" \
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
    rc=0; out="$(run_in_env "$tdir" MOCK_UID=1000 MOCK_RC_FAIL=1 MOCK_SUDO_FAIL=1 bash "$UNINSTALL_SH" 2>&1)" || rc=$?
    assert_eq "$rc" "1" "uninstall exits 1 when reversion fails"
    assert_contains "$out" "[FAIL] Uninstall incomplete" "uninstall reports incomplete status"
    assert_contains "$out" "sudo resolvconf -d dns" "uninstall prints manual recovery command"
    assert_not_contains "$out" "Verified: all DNS overrides restored" "uninstall does not claim false success"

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

    # Default URL uses pinned tag v1.0.1, not main
    out="$(run_in_env "$tdir" bash -s < "$INSTALL_ROOT" 2>&1)"
    assert_exists "$tdir/localbin/dns" "remote curl install installs dns"
    assert_contains "$out" "[OK] Installed" "remote install prints [OK]"
    assert_contains "$(cat "$curl_log")" "/v1.0.1/linux/install.sh" "remote install defaults to tagged release v1.0.1"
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
    assert_contains "$(cat "$curl_log")" "/v1.0.1/linux/bin/dns" "remote uninstall defaults to tagged release v1.0.1"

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
    assert_eq "${out_cli//$d_cli/<TDIR>}" "${out_root//$d_root/<TDIR>}" "root uninstall --dry-run output parity"

    out_cli="$(run_in_env "$d_cli" dns uninstall 2>&1)" || rc_cli=$?
    out_sh="$(run_in_env "$d_sh" bash "$UNINSTALL_SH" 2>&1)" || rc_sh=$?
    out_root="$(run_in_env "$d_root" bash "$UNINSTALL_ROOT" 2>&1)" || rc_root=$?
    assert_eq "$rc_cli" "$rc_sh" "uninstall.sh exit code parity on clean run"
    assert_eq "$rc_cli" "$rc_root" "root uninstall exit code parity on clean run"
    assert_eq "${out_cli//$d_cli/<TDIR>}" "${out_sh//$d_sh/<TDIR>}" "uninstall.sh output parity on clean run"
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
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns")" "10.1.1.1" "signal rollback restores prior openresolv IP"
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
    out="$(env HOME="$tdir/home" DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
        XDG_CONFIG_HOME="$tdir/custom_xdg" DNS_TEST_DOMAIN="internal.test" \
        UNRELATED_SECRET="do_not_forward" \
        MOCK_UID=1000 MOCK_LOG="$slog" \
        PATH="$tdir/bin:$tdir/localbin:/usr/bin:/bin" \
        dns on 2>&1 || true)"
    assert_contains "$(cat "$slog")" "DNS_TEST_DOMAIN=internal.test" "sudo passes through DNS_TEST_DOMAIN"
    assert_contains "$(cat "$slog")" "XDG_CONFIG_HOME=$tdir/custom_xdg" "sudo passes through XDG_CONFIG_HOME"
    assert_contains "$(cat "$slog")" "DNS_ROOT=$tdir/root" "sudo passes through DNS_ROOT"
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
    out="$(env HOME="$tdir/home" DNS_ROOT="$tdir/root" DNS_BIN_DIR="$tdir/localbin" \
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
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "new NM override written under /run"
    assert_contains "$out" "Removed old managed NetworkManager drop-in" "reports migration removal"

    # Tool-managed old /etc file is removed on `off`
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=8.8.8.8\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf"
    run_in_env "$tdir" dns off >/dev/null
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "old managed /etc NM file removed on off"
    assert_absent "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "/run NM file removed on off"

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
    assert_eq "$out" "dns v1.0.1" "dns --version outputs v1.0.1"
    out="$(run_in_env "$tdir" dns -V 2>&1)"
    assert_eq "$out" "dns v1.0.1" "dns -V outputs v1.0.1"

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
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dns")" "1.1.1.1" "work profile applied 1.1.1.1"

    # Missing profile rejected cleanly
    rc=0; run_in_env "$tdir" dns on missing_prof >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "5" "dns on unknown profile exits 5"

    # Drift detection: matching set (even reordered) -> NO warning
    printf 'nameserver 1.0.0.1\nnameserver 1.1.1.1\n' > "$tdir/root/etc/resolv.conf"
    out="$(run_in_env "$tdir" dns status --fast 2>&1)"
    assert_not_contains "$out" "drift" "no false drift warning when servers match in different order"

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
    assert_exists "$tdir/root/run/resolvconf/interfaces/dns" "dns set leaves only openresolv override active"
    run_in_env "$tdir" dns off >/dev/null

    # Seed stale systemd-resolved override while openresolv is top detected manager
    printf 'INTERFACE=eth0\nSERVERS=10.4.0.1\nPREV_CAPTURED=1\nPREV_DNS=192.168.1.1\nPREV_DOMAINS=local\nPREV_DEFAULT_ROUTE=no\n' > "$tdir/root/run/dns.resolved.state"
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_absent "$tdir/root/run/dns.resolved.state" "dns on clears stale override from other manager"
    assert_exists "$tdir/root/run/resolvconf/interfaces/dns" "dns on leaves only openresolv override active"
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
    rm -f "$tdir/root/run/resolvconf/interfaces/dns"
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
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "switch apply failure restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dns.conf")" "10.20.0.1" "switch apply failure restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "switch apply failure leaves no openresolv override"

    # B. Lookup failure during switch from NetworkManager -> openresolv restores NM override
    tdir="$(setup_env tx_lookup all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.2\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    rc=0; out="$(run_in_env "$tdir" MOCK_LOOKUP_FAIL=1 dns set 10.30.0.2 2>&1)" || rc=$?
    assert_eq "$rc" "8" "switch lookup failure exits 8"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "switch lookup failure restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dns.conf")" "10.20.0.2" "switch lookup failure restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "switch lookup failure removes openresolv override"

    # C. Config write failure during active switch from NetworkManager -> openresolv restores NM override
    tdir="$(setup_env tx_cfg all)"
    printf '# Managed by dns; do not edit manually.\n[global-dns-domain-*]\nservers=10.20.0.3\n' > "$tdir/root/run/NetworkManager/conf.d/99-dns.conf"
    mkdir -p "$tdir/home/.config/dns"
    printf 'KEEP\n' > "$tdir/victim"
    ln -sf "$tdir/victim" "$tdir/home/.config/dns/config"
    rc=0; out="$(run_in_env "$tdir" dns set --no-verify 10.30.0.3 2>&1)" || rc=$?
    assert_eq "$rc" "10" "switch config write failure exits 10"
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "switch config write failure restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dns.conf")" "10.20.0.3" "switch config write failure restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "switch config write failure removes openresolv override"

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
    assert_exists "$tdir/root/run/NetworkManager/conf.d/99-dns.conf" "switch SIGTERM restores NM drop-in"
    assert_contains "$(cat "$tdir/root/run/NetworkManager/conf.d/99-dns.conf")" "10.20.0.4" "switch SIGTERM restores original NM IP"
    assert_absent "$tdir/root/run/resolvconf/interfaces/dns" "switch SIGTERM removes openresolv override"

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

printf '\nSummary: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
