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
    local tdir="$TMP_BASE/$name"
    rm -rf "$tdir"
    mkdir -p "$tdir/root/etc/NetworkManager/conf.d" "$tdir/root/run/resolvconf/interfaces" "$tdir/bin" "$tdir/home" "$tdir/localbin" "$tdir/log"
    touch "$tdir/root/etc/resolvconf.conf"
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
    DROPIN="${DNS_ROOT}/etc/NetworkManager/conf.d/99-dns.conf"
    if [ -f "$DROPIN" ]; then
        srvs="$(sed -n 's/^servers=//p' "$DROPIN" | tr ',' ' ')"
        { for s in $srvs; do printf 'nameserver %s\n' "$s"; done; } > "${DNS_ROOT}/etc/resolv.conf"
    else
        printf 'nameserver 192.168.1.1\n' > "${DNS_ROOT}/etc/resolv.conf"
    fi
fi
EOF
    chmod +x "$tdir/bin/nmcli"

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
        shift; iface="$1"; shift
        { for s in "$@"; do printf 'nameserver %s\n' "$s"; done; } > "${DNS_ROOT}/etc/resolv.conf" ;;
    revert)
        printf 'nameserver 192.168.1.1\n' > "${DNS_ROOT}/etc/resolv.conf" ;;
    query)
        [ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 1 || exit 0 ;;
esac
EOF
    chmod +x "$tdir/bin/resolvectl"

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
exec "$@"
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

# 1. Install produces ONLY single `dns` command (zero legacy aliases) + transparent output + legacy warning.
test_install_single_command_and_legacy_warn() {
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
    assert_contains "$out" "[WARN] Legacy files detected" "install warns about legacy artifacts"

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
    assert_contains "$out" "dns <on|off|set|status|presets|uninstall|help>" "help shows unified dns commands"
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

    # Status shows saved config & Config path + legacy warnings
    touch "$tdir/root/etc/dnsctl.conf"
    out="$(run_in_env "$tdir" MOCK_UID=1000 dns status --fast 2>&1)"
    assert_contains "$out" "Custom DNS : off" "status reports off"
    assert_contains "$out" "Saved      : 10.0.0.2 10.0.0.3" "status reports saved servers"
    assert_contains "$out" "Config     : $tdir/home/.config/dns/config" "status reports config path"
    assert_contains "$out" "Lookup     : skipped" "status --fast skips lookup"
    assert_contains "$out" "Legacy config found" "status warns about legacy /etc/dnsctl.conf"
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
    tdir="$(setup_env be_nm)"
    rm -f "$tdir/bin/resolvconf" "$tdir/root/etc/resolvconf.conf"
    run_in_env "$tdir" dns set 2001:4860:4860::8888 8.8.8.8 >/dev/null
    out="$(run_in_env "$tdir" dns on --no-verify 2>&1)"
    assert_contains "$out" "Manager: NetworkManager" "NM backend enabled"
    assert_exists "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "NM drop-in created"
    assert_contains "$out" "skipped (--no-verify)" "output notes skipped verification"
    out="$(run_in_env "$tdir" dns off 2>&1)"
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "NM drop-in removed on off"
    assert_contains "$(cat "$tdir/log/calls.log")" "nmcli general reload conf" "NM reloaded on off"

    # systemd-resolved
    tdir="$(setup_env be_resolved)"
    rm -f "$tdir/bin/resolvconf" "$tdir/bin/nmcli" "$tdir/root/etc/resolvconf.conf"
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

# 7. Self-contained uninstall (missing binary fallback, ALL 3 backends reloaded/reverted, legacy + temp leftovers, --dry-run, rmdir).
test_uninstall_complete_and_missing_binary() {
    local tdir out rc

    # Missing binary + openresolv + NM + resolved + legacy + temp leftovers + unrelated file check
    tdir="$(setup_env uninst_all)"
    rm -f "$tdir/localbin/dns"
    # Legacy shortcuts (including broken symlink)
    ln -sf dnsctl "$tdir/localbin/dns-on"
    touch "$tdir/localbin/dnsctl" "$tdir/localbin/dns-off"
    # openresolv new + legacy
    printf 'nameserver 1.1.1.1\n' > "$tdir/root/run/resolvconf/interfaces/dns"
    printf 'nameserver 8.8.8.8\n' > "$tdir/root/run/resolvconf/interfaces/dnsctl"
    # NM new + legacy + atomic temp leftover
    printf '[global-dns-domain-*]\nservers=1.1.1.1\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf"
    printf '[global-dns-domain-*]\nservers=8.8.8.8\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf"
    touch "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf.Ab12Cd"
    # systemd-resolved new + legacy + temp leftover
    printf 'INTERFACE=eth0\nSERVERS=1.1.1.1\n' > "$tdir/root/run/dns.resolved.state"
    printf 'INTERFACE=eth1\nSERVERS=8.8.8.8\n' > "$tdir/root/run/dnsctl.resolved.state"
    touch "$tdir/root/run/dns.resolved.state.Xy98Zw"
    # locks + legacy global conf + temp leftover
    touch "$tdir/root/run/dns.lock" "$tdir/root/run/dnsctl.lock" "$tdir/root/etc/dnsctl.conf" "$tdir/root/etc/dnsctl.conf.Qw12Er"
    # Home config + temp leftover
    mkdir -p "$tdir/home/.config/dns"
    printf 'SERVERS="10.0.0.2"\n' > "$tdir/home/.config/dns/config"
    touch "$tdir/home/.config/dns/config.Za34Bc"

    # First --dry-run must NOT change anything
    out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" --dry-run 2>&1)"
    assert_contains "$out" "[DRY-RUN]" "dry-run outputs preview lines"
    assert_exists "$tdir/home/.config/dns/config" "dry-run keeps config"
    assert_exists "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "dry-run keeps NM drop-in"

    # Real self-contained uninstall
    out="$(run_in_env "$tdir" bash "$UNINSTALL_SH" 2>&1)"
    assert_contains "$out" "[OK] Verified: all DNS overrides restored and all dns files removed." "uninstall prints verified success"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvconf -d dns" "missing-binary fallback reverts openresolv dns"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvconf -d dnsctl" "missing-binary fallback reverts legacy openresolv dnsctl"
    assert_contains "$(cat "$tdir/log/calls.log")" "nmcli general reload conf" "missing-binary fallback reloads NetworkManager"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert eth0" "missing-binary fallback reverts resolved eth0"
    assert_contains "$(cat "$tdir/log/calls.log")" "resolvectl revert eth1" "missing-binary fallback reverts legacy resolved eth1"
    for p in \
        "$tdir/localbin/dns-on" "$tdir/localbin/dnsctl" "$tdir/localbin/dns-off" \
        "$tdir/root/run/resolvconf/interfaces/dns" "$tdir/root/run/resolvconf/interfaces/dnsctl" \
        "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf" \
        "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf.Ab12Cd" \
        "$tdir/root/run/dns.resolved.state" "$tdir/root/run/dnsctl.resolved.state" "$tdir/root/run/dns.resolved.state.Xy98Zw" \
        "$tdir/root/run/dns.lock" "$tdir/root/run/dnsctl.lock" \
        "$tdir/root/etc/dnsctl.conf" "$tdir/root/etc/dnsctl.conf.Qw12Er" \
        "$tdir/home/.config/dns/config" "$tdir/home/.config/dns/config.Za34Bc" \
        "$tdir/home/.config/dns"; do
        assert_absent "$p" "removed $p"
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
    printf '[global-dns-domain-*]\nservers=1.1.1.1\n' > "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf"
    out="$(run_in_env "$tdir" MOCK_NM_STATE="stopped" bash "$UNINSTALL_SH" 2>&1)"
    assert_absent "$tdir/root/etc/NetworkManager/conf.d/99-dns.conf" "removes NM drop-in even when NM stopped"
    assert_contains "$out" "NetworkManager is not running" "warns NM reload skipped when stopped"
}

# 9. Root `install` and `uninstall` launchers: Linux-only rejection + remote mock curl.
test_root_launchers() {
    local tdir out rc os
    tdir="$(setup_env launchers)"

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

    # Remote curl simulation for both install and uninstall (piped stdin!)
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
case "\$url" in
    */linux/install.sh)   cp "$INSTALL_SH" "\$out" ;;
    */linux/bin/dns)      cp "$DNS_BIN" "\$out" ;;
    */linux/uninstall.sh) cp "$UNINSTALL_SH" "\$out" ;;
    *) exit 22 ;;
esac
EOF
    chmod +x "$tdir/bin/uname" "$tdir/bin/curl"
    rm -f "$tdir/localbin/dns"

    out="$(run_in_env "$tdir" bash -s < "$INSTALL_ROOT" 2>&1)"
    assert_exists "$tdir/localbin/dns" "remote curl install installs dns"
    assert_contains "$out" "[OK] Installed" "remote install prints [OK]"

    out="$(run_in_env "$tdir" bash -s -- --dry-run < "$UNINSTALL_ROOT" 2>&1)"
    assert_contains "$out" "[DRY-RUN]" "remote curl uninstall supports --dry-run"
    assert_exists "$tdir/localbin/dns" "remote dry-run keeps dns"

    out="$(run_in_env "$tdir" bash -s < "$UNINSTALL_ROOT" 2>&1)"
    assert_absent "$tdir/localbin/dns" "remote curl uninstall removes dns"
    assert_contains "$out" "[OK] Verified:" "remote curl uninstall verifies clean state"
}

test_install_single_command_and_legacy_warn
test_cli_surface_and_unset_refusal
test_home_first_and_validation
test_sudo_user_home_resolution
test_backends_and_rollback
test_lock_contention
test_uninstall_complete_and_missing_binary
test_uninstall_honest_failure
test_root_launchers

printf '\nSummary: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
