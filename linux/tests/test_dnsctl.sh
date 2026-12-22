#!/usr/bin/env bash
# Isolated mock-root test suite for dnsctl (never touches host system files).
set -euo pipefail

REPO_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DNSCTL_BIN="$REPO_DIR/bin/dnsctl"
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

# Build an isolated mock root + mock bin directory for a single test scenario.
setup_env() {
    local name="$1"
    local tdir="$TMP_BASE/$name"
    rm -rf "$tdir"
    mkdir -p "$tdir/root/etc/NetworkManager/conf.d" "$tdir/root/run/resolvconf/interfaces" "$tdir/bin" "$tdir/state"
    touch "$tdir/root/etc/resolvconf.conf"
    printf 'nameserver 192.168.1.1\n' > "$tdir/root/etc/resolv.conf"

    # Mock id returning 0 so mutating commands run against DNSCTL_ROOT without host sudo.
    cat > "$tdir/bin/id" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" = "-u" ] && { echo 0; exit 0; }
exec /usr/bin/id "$@"
EOF
    chmod +x "$tdir/bin/id"

    # Mock openresolv storing interface files inside DNSCTL_ROOT.
    cat > "$tdir/bin/resolvconf" <<'EOF'
#!/usr/bin/env bash
# openresolv mock
set -euo pipefail
IFACE_DIR="${DNSCTL_ROOT}/run/resolvconf/interfaces"
mkdir -p "$IFACE_DIR"
[ "${MOCK_RC_FAIL:-0}" = "1" ] && exit 1
while [ $# -gt 0 ]; do
    case "$1" in
        -a)
            cat > "$IFACE_DIR/$2"
            { cat "$IFACE_DIR/$2"; printf 'nameserver 192.168.1.1\n'; } > "${DNSCTL_ROOT}/etc/resolv.conf"
            exit 0 ;;
        -d)
            rm -f "$IFACE_DIR/$2"
            printf 'nameserver 192.168.1.1\n' > "${DNSCTL_ROOT}/etc/resolv.conf"
            exit 0 ;;
        -l)
            [ -f "$IFACE_DIR/$2" ] && cat "$IFACE_DIR/$2"
            exit 0 ;;
        *) shift ;;
    esac
done
EOF
    chmod +x "$tdir/bin/resolvconf"

    # Mock NetworkManager nmcli.
    cat > "$tdir/bin/nmcli" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = "-t" ] && [ "${2:-}" = "-f" ] && [ "${3:-}" = "RUNNING" ]; then
    echo "${MOCK_NM_STATE:-running}"
    exit 0
fi
[ "${MOCK_NM_FAIL:-0}" = "1" ] && exit 1
if [ "${1:-}" = "general" ] && [ "${2:-}" = "reload" ]; then
    DROPIN="${DNSCTL_ROOT}/etc/NetworkManager/conf.d/99-dnsctl.conf"
    if [ -f "$DROPIN" ]; then
        srvs="$(sed -n 's/^servers=//p' "$DROPIN" | tr ',' ' ')"
        { for s in $srvs; do printf 'nameserver %s\n' "$s"; done; } > "${DNSCTL_ROOT}/etc/resolv.conf"
    else
        printf 'nameserver 192.168.1.1\n' > "${DNSCTL_ROOT}/etc/resolv.conf"
    fi
fi
EOF
    chmod +x "$tdir/bin/nmcli"

    # Mock getent supporting pass, fail, or pass-on-attempt-N.
    cat > "$tdir/bin/getent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 2
if [ -n "${MOCK_LOOKUP_SUCCEED_ON:-}" ]; then
    cnt_file="${DNSCTL_ROOT}/state_lookup_count"
    c=0
    [ -f "$cnt_file" ] && c="$(cat "$cnt_file")"
    c=$((c + 1))
    echo "$c" > "$cnt_file"
    [ "$c" -ge "$MOCK_LOOKUP_SUCCEED_ON" ] && exit 0 || exit 2
fi
echo "93.184.216.34 example.com"
EOF
    chmod +x "$tdir/bin/getent"

    # Fast sleep shim for retry/test speed when MOCK_FAST_SLEEP=1.
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
[ "${MOCK_FAST_SLEEP:-1}" = "1" ] && exit 0
exec /bin/sleep "$@"
EOF
    chmod +x "$tdir/bin/sleep"

    ln -sf "$DNSCTL_BIN" "$tdir/bin/dnsctl"
    ln -sf "$DNSCTL_BIN" "$tdir/bin/dns-on"
    ln -sf "$DNSCTL_BIN" "$tdir/bin/dns-off"
    ln -sf "$DNSCTL_BIN" "$tdir/bin/dns-set"
    ln -sf "$DNSCTL_BIN" "$tdir/bin/dns-status"
    printf '%s' "$tdir"
}

run_in_env() {
    local tdir="$1"
    shift
    DNSCTL_ROOT="$tdir/root" PATH="$tdir/bin:/usr/bin:/bin" "$@"
}

# 1. Valid/invalid IPs, built-in presets, removed flags, permissions
test_set_and_validation() {
    local tdir out rc=0
    tdir="$(setup_env set_val)"

    out="$(run_in_env "$tdir" dns-set 1.1.1.1 2606:4700:4700::1111)"
    assert_contains "$out" "Saved DNS servers: 1.1.1.1 2606:4700:4700::1111" "dns-set accepts IPv4 + IPv6"
    assert_eq "$(stat -c '%a' "$tdir/root/etc/dnsctl.conf")" "644" "config permissions are 0644"

    run_in_env "$tdir" dns-set google >/dev/null
    assert_contains "$(cat "$tdir/root/etc/dnsctl.conf")" 'SERVERS="8.8.8.8 8.8.4.4"' "preset google resolves"
    run_in_env "$tdir" dns-set quad9 >/dev/null
    assert_contains "$(cat "$tdir/root/etc/dnsctl.conf")" 'SERVERS="9.9.9.9 149.112.112.112"' "preset quad9 resolves"
    run_in_env "$tdir" dns-set ::1 fe80:: 1:2:3:4:5:6:7:8 >/dev/null
    assert_contains "$(cat "$tdir/root/etc/dnsctl.conf")" 'SERVERS="::1 fe80:: 1:2:3:4:5:6:7:8"' "edge-case valid IPv6 accepted"

    for bad in "256.1.1.1" "01.1.1.1" "1.2.3" "example.com" "::" "1::2::3" "1:2:3:4:5:6:7" "unknown_preset"; do
        rc=0; run_in_env "$tdir" dns-set "$bad" 2>/dev/null || rc=$?
        assert_eq "$rc" "4" "rejects invalid IP/preset '$bad' with exit 4"
    done

    rc=0; run_in_env "$tdir" dns-set 2>/dev/null || rc=$?
    assert_eq "$rc" "5" "dns-set with no args exits 5"

    for removed in "dns-set --save foo 1.1.1.1" "dns-set --delete foo" "dns-set --list" "dns-on --persist" "dns-on -y" "dns-on --yes" "dnsctl boot-sync"; do
        rc=0
        # shellcheck disable=SC2086
        run_in_env "$tdir" $removed 2>/dev/null || rc=$?
        assert_eq "$rc" "1" "removed option/command '$removed' exits 1"
    done
}

# 2. Missing, empty, unreadable, and malformed config recovery
test_config_recovery() {
    local tdir out
    tdir="$(setup_env cfg_rec)"

    # Missing config -> cloudflare fallback
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "1.1.1.1 1.0.0.1" "missing config defaults to cloudflare"
    run_in_env "$tdir" dns-off >/dev/null

    # Empty config
    : > "$tdir/root/etc/dnsctl.conf"
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "1.1.1.1 1.0.0.1" "empty config defaults to cloudflare"
    run_in_env "$tdir" dns-off >/dev/null

    # Unreadable config (000)
    printf 'SERVERS="8.8.8.8"\n' > "$tdir/root/etc/dnsctl.conf"
    chmod 000 "$tdir/root/etc/dnsctl.conf"
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "1.1.1.1 1.0.0.1" "unreadable config defaults to cloudflare without crash"
    chmod 0644 "$tdir/root/etc/dnsctl.conf"
    run_in_env "$tdir" dns-off >/dev/null

    # Malformed config
    printf 'GARBAGE_LINE\nSERVERS="999.999.999.999"\nUNKNOWN=1\n' > "$tdir/root/etc/dnsctl.conf"
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "1.1.1.1 1.0.0.1" "malformed config defaults to cloudflare without crash"
}

# 3. Idempotency, backend precedence, and preserving unrelated DNS entries
test_idempotency_and_backends() {
    local tdir out
    tdir="$(setup_env idem)"
    printf 'nameserver 10.0.0.1\n' > "$tdir/root/run/resolvconf/interfaces/wlan0"
    printf '[main]\ndns=default\n' > "$tdir/root/etc/NetworkManager/conf.d/10-other.conf"

    run_in_env "$tdir" dns-set cloudflare >/dev/null
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "backend: openresolv" "openresolv preferred over NetworkManager"
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "1.1.1.1 1.0.0.1" "dns-on is idempotent"

    out="$(run_in_env "$tdir" dns-off)"
    assert_contains "$out" "original DNS restored" "dns-off restores DNS"
    out="$(run_in_env "$tdir" dns-off)"
    assert_contains "$out" "already off" "dns-off is idempotent"
    assert_eq "$([ -f "$tdir/root/run/resolvconf/interfaces/wlan0" ] && echo yes)" "yes" "unrelated resolvconf iface preserved"

    # Remove resolvconf so NetworkManager backend is selected
    rm -f "$tdir/bin/resolvconf" "$tdir/root/etc/resolvconf.conf"
    out="$(run_in_env "$tdir" dns-on)"
    assert_contains "$out" "backend: NetworkManager" "NetworkManager selected when openresolv absent"
    assert_eq "$([ -f "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf" ] && echo yes)" "yes" "NM drop-in created"
    run_in_env "$tdir" dns-off >/dev/null
    assert_eq "$([ ! -f "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf" ] && echo yes)" "yes" "NM drop-in removed"
    assert_eq "$([ -f "$tdir/root/etc/NetworkManager/conf.d/10-other.conf" ] && echo yes)" "yes" "unrelated NM conf.d preserved"
}

# 4. Exact rollback (off->A, A->B on openresolv & NM, 3-retry success, backend fail, signal)
test_rollback_and_retries() {
    local tdir rc=0 out
    tdir="$(setup_env rb)"

    # 3-retry lookup succeeds on attempt 3
    run_in_env "$tdir" dns-set cloudflare >/dev/null
    MOCK_LOOKUP_SUCCEED_ON=3 run_in_env "$tdir" dns-on >/dev/null
    assert_eq "$(cat "$tdir/root/state_lookup_count")" "3" "lookup retries up to attempt 3 and succeeds"
    run_in_env "$tdir" dns-off >/dev/null

    # off -> A lookup fails -> rolls back to off
    rc=0; MOCK_LOOKUP_FAIL=1 run_in_env "$tdir" dns-on 2>/dev/null || rc=$?
    assert_eq "$rc" "8" "off->A lookup failure exits 8"
    assert_eq "$([ ! -f "$tdir/root/run/resolvconf/interfaces/dnsctl" ] && echo off)" "off" "off->A rollback removes entry"

    # A -> B via dns-set fails lookup -> restores servers A and config A (openresolv)
    run_in_env "$tdir" dns-on >/dev/null
    rc=0; MOCK_LOOKUP_FAIL=1 run_in_env "$tdir" dns-set 203.0.113.55 2>/dev/null || rc=$?
    assert_eq "$rc" "8" "A->B lookup failure exits 8"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dnsctl")" "1.1.1.1" "A->B rollback restores openresolv server A (1.1.1.1)"
    assert_contains "$(cat "$tdir/root/etc/dnsctl.conf")" 'SERVERS="1.1.1.1 1.0.0.1"' "A->B rollback preserves config A"

    # A -> B via dns-on (config edited to B while A active) fails -> restores A (bug fix!)
    printf 'SERVERS="203.0.113.77"\n' > "$tdir/root/etc/dnsctl.conf"
    rc=0; MOCK_LOOKUP_FAIL=1 run_in_env "$tdir" dns-on 2>/dev/null || rc=$?
    assert_eq "$rc" "8" "dns-on A->B failure exits 8"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dnsctl")" "1.1.1.1" "dns-on A->B rollback restores active server A"

    # Backend failure exits 7 and rolls back
    rc=0; MOCK_RC_FAIL=1 run_in_env "$tdir" dns-set 8.8.8.8 2>/dev/null || rc=$?
    assert_eq "$rc" "7" "resolvconf failure exits 7"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dnsctl")" "1.1.1.1" "backend failure preserves server A"

    # NetworkManager A -> B rollback test
    run_in_env "$tdir" dns-off >/dev/null
    rm -f "$tdir/bin/resolvconf" "$tdir/root/etc/resolvconf.conf"
    run_in_env "$tdir" dns-set google >/dev/null
    run_in_env "$tdir" dns-on >/dev/null
    rc=0; MOCK_LOOKUP_FAIL=1 run_in_env "$tdir" dns-set 203.0.113.99 2>/dev/null || rc=$?
    assert_eq "$rc" "8" "NM A->B lookup failure exits 8"
    assert_contains "$(cat "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf")" "servers=8.8.8.8,8.8.4.4" "NM A->B rollback restores drop-in A"

    # Signal interruption mid-lookup restores prior state and exits 9
    env DNSCTL_ROOT="$tdir/root" PATH="$tdir/bin:/usr/bin:/bin" MOCK_FAST_SLEEP=0 MOCK_LOOKUP_FAIL=1 \
        "$tdir/bin/dns-set" 203.0.113.88 >/dev/null 2>&1 &
    local pid=$!
    sleep 0.4
    kill -TERM "$pid" 2>/dev/null || true
    rc=0; wait "$pid" || rc=$?
    assert_eq "$rc" "9" "SIGTERM during mutation exits 9"
    assert_contains "$(cat "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf")" "servers=8.8.8.8,8.8.4.4" "SIGTERM restores prior NM servers A"
    out="$(find "$tdir/root/etc" -name '*.??????' | wc -l)"
    assert_eq "$out" "0" "SIGTERM leaves no orphaned temp files"
}

# 5. flock concurrency locking and 0600 lock file permissions
test_flock() {
    local tdir rc=0
    tdir="$(setup_env flock)"

    # Newly created lock file must have mode 0600
    run_in_env "$tdir" dns-on >/dev/null
    assert_eq "$(stat -c '%a' "$tdir/root/run/dnsctl.lock")" "600" "new lock file has mode 0600"

    # Pre-existing 0644 lock file must be tightened to 0600
    chmod 0644 "$tdir/root/run/dnsctl.lock"
    run_in_env "$tdir" dns-off >/dev/null
    assert_eq "$(stat -c '%a' "$tdir/root/run/dnsctl.lock")" "600" "pre-existing 0644 lock file tightened to 0600"

    (
        flock -x 9
        sleep 2
    ) 9>"$tdir/root/run/dnsctl.lock" &
    local holder=$!
    sleep 0.2
    rc=0
    run_in_env "$tdir" dns-on 2>/dev/null || rc=$?
    kill "$holder" 2>/dev/null || true
    wait "$holder" 2>/dev/null || true
    assert_eq "$rc" "6" "concurrent command rejected with exit 6 when lock held"
}

# 6. Unprivileged dns-status output (4 lines, no root required)
test_status_unprivileged() {
    local tdir out lines
    tdir="$(setup_env status)"

    # Remove mock id so dns-status runs genuinely unprivileged
    rm -f "$tdir/bin/id"
    out="$(run_in_env "$tdir" dns-status)"
    lines="$(printf '%s\n' "$out" | wc -l)"
    assert_eq "$lines" "5" "dns-status outputs 5 lines"
    assert_contains "$out" "Custom DNS : off" "unprivileged dns-status reports off"
    assert_contains "$out" "Saved      : none" "unprivileged dns-status reports Saved none"
    assert_contains "$out" "Lookup     : ok" "unprivileged dns-status reports lookup ok"

    # Restore mock id to test dns-set while off and enable custom DNS
    cat > "$tdir/bin/id" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" = "-u" ] && { echo 0; exit 0; }
exec /usr/bin/id "$@"
EOF
    chmod +x "$tdir/bin/id"
    run_in_env "$tdir" dns-set 9.9.9.9 >/dev/null
    out="$(run_in_env "$tdir" dns-status)"
    assert_contains "$out" "Custom DNS : off" "dns-set when off keeps Custom DNS off"
    assert_contains "$out" "Saved      : 9.9.9.9" "dns-status shows saved server 9.9.9.9 when off"
    run_in_env "$tdir" dns-set cloudflare >/dev/null
    run_in_env "$tdir" dns-on >/dev/null

    rm -f "$tdir/bin/id"
    out="$(run_in_env "$tdir" dns-status)"
    lines="$(printf '%s\n' "$out" | wc -l)"
    assert_eq "$lines" "5" "dns-status outputs 5 lines when on"
    assert_contains "$out" "Custom DNS : on" "unprivileged dns-status reports on"
    assert_contains "$out" "1.1.1.1" "unprivileged dns-status shows active custom server"
}

# 6b. Non-root dns-status finds resolvconf when it only lives in sbin
test_nonroot_status_sbin_path() {
    local tdir out
    tdir="$(setup_env sbin_status)"

    run_in_env "$tdir" dns-on >/dev/null
    mkdir -p "$tdir/root/usr/sbin"
    mv "$tdir/bin/resolvconf" "$tdir/root/usr/sbin/resolvconf"
    rm -f "$tdir/bin/id"

    out="$(run_in_env "$tdir" dns-status)"
    assert_contains "$out" "Manager    : openresolv" "non-root dns-status finds resolvconf in sbin"
    assert_contains "$out" "Custom DNS : on" "non-root dns-status reports custom DNS on via openresolv"
}

# 7. sudo elevation, missing sudo, no manager, help
test_elevation_nomgr_help() {
    local tdir out rc=0
    tdir="$(setup_env elev)"
    rm -f "$tdir/bin/id"

    # Missing sudo exits 2 (use restricted PATH without sudo)
    mkdir -p "$tdir/nosudo_bin"
    ln -sf "$DNSCTL_BIN" "$tdir/nosudo_bin/dns-on"
    for tool in bash env basename dirname id; do
        ln -sf "$(command -v "$tool")" "$tdir/nosudo_bin/$tool"
    done
    rc=0; DNSCTL_ROOT="$tdir/root" PATH="$tdir/nosudo_bin" dns-on 2>/dev/null || rc=$?
    assert_eq "$rc" "2" "non-root without sudo exits 2"

    # Mock sudo auto-elevation works
    cat > "$tdir/bin/sudo" <<EOF
#!/usr/bin/env bash
[ "\${1:-}" = "--" ] && shift
mkdir -p "$tdir/elev_bin"
printf '#!/usr/bin/env bash\n[ "\${1:-}" = "-u" ] && { echo 0; exit 0; }\nexec /usr/bin/id "\$@"\n' > "$tdir/elev_bin/id"
chmod +x "$tdir/elev_bin/id"
echo "sudo_called" > "$tdir/state/sudo"
PATH="$tdir/elev_bin:\$PATH" exec "\$@"
EOF
    chmod +x "$tdir/bin/sudo"
    run_in_env "$tdir" dns-on >/dev/null
    assert_eq "$(cat "$tdir/state/sudo")" "sudo_called" "non-root auto-elevates via sudo"

    # No supported manager exits 3
    rm -f "$tdir/bin/resolvconf" "$tdir/root/etc/resolvconf.conf"
    rc=0; MOCK_NM_STATE=stopped run_in_env "$tdir" dns-off 2>/dev/null || rc=$?
    assert_eq "$rc" "3" "no supported DNS manager exits 3"
    out="$(MOCK_NM_STATE=stopped run_in_env "$tdir" dns-status)"
    assert_contains "$out" "Manager    : unknown" "dns-status reports unknown manager cleanly"

    # Help on all 5 names
    for cmd in dnsctl dns-on dns-off dns-set dns-status; do
        out="$(run_in_env "$tdir" "$cmd" --help)"
        lines="$(printf '%s\n' "$out" | wc -l)"
        assert_eq "$((lines >= 2 && lines <= 3))" "1" "$cmd --help is 2-3 lines"
    done
}

# 8. install.sh and uninstall.sh lifecycle (~/.local/bin)
test_install_uninstall() {
    local tdir out
    tdir="$(setup_env inst)"
    rm -rf "$tdir/root/etc/dnsctl.conf" "$tdir/home"
    mkdir -p "$tdir/home"

    out="$(HOME="$tdir/home" PATH="/usr/bin:/bin" bash "$REPO_DIR/install.sh")"
    assert_eq "$([ -x "$tdir/home/.local/bin/dnsctl" ] && echo yes)" "yes" "install.sh copies bin/dnsctl to ~/.local/bin"
    assert_eq "$([ -L "$tdir/home/.local/bin/dns-on" ] && echo yes)" "yes" "install.sh creates dns-on symlink in ~/.local/bin"
    assert_contains "$out" "Add $tdir/home/.local/bin to your PATH" "install.sh prints PATH hint when missing"
    assert_eq "$([ ! -d "$tdir/root/etc/systemd" ] && echo yes)" "yes" "install.sh creates no systemd files"

    HOME="$tdir/home" DNSCTL_ROOT="$tdir/root" PATH="$tdir/bin:/usr/bin:/bin" "$tdir/home/.local/bin/dns-on" >/dev/null
    assert_eq "$([ -f "$tdir/root/run/resolvconf/interfaces/dnsctl" ] && echo on)" "on" "installed dns-on activates DNS"

    touch "$tdir/root/run/dnsctl.resolved.state"
    HOME="$tdir/home" DNSCTL_ROOT="$tdir/root" PATH="$tdir/bin:/usr/bin:/bin" bash "$REPO_DIR/uninstall.sh" >/dev/null
    assert_eq "$([ ! -f "$tdir/root/run/resolvconf/interfaces/dnsctl" ] && echo off)" "off" "uninstall.sh runs dns-off first"
    assert_eq "$([ ! -e "$tdir/home/.local/bin/dnsctl" ] && [ ! -e "$tdir/home/.local/bin/dns-on" ] && [ ! -e "$tdir/root/etc/dnsctl.conf" ] && [ ! -e "$tdir/root/run/dnsctl.lock" ] && [ ! -e "$tdir/root/run/dnsctl.resolved.state" ] && echo clean)" "clean" "uninstall.sh removes installed, config, and runtime files"

    # Leftover NM drop-in is removed even if dns-off is missing/fails
    mkdir -p "$tdir/root/etc/NetworkManager/conf.d"
    touch "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf"
    HOME="$tdir/home" DNSCTL_ROOT="$tdir/root" PATH="/usr/bin:/bin" bash "$REPO_DIR/uninstall.sh" >/dev/null
    assert_eq "$([ ! -e "$tdir/root/etc/NetworkManager/conf.d/99-dnsctl.conf" ] && echo removed)" "removed" "uninstall.sh removes leftover NM drop-in even when dns-off is absent"
}

test_hardening_and_optimizations() {
    local tdir out rc=0
    tdir="$(setup_env harden)"

    # 1. IPv4-mapped IPv6 validation
    run_in_env "$tdir" dns-set "::ffff:1.1.1.1" >/dev/null
    assert_eq "$(grep '^SERVERS=' "$tdir/root/etc/dnsctl.conf")" 'SERVERS="::ffff:1.1.1.1"' "accepts valid IPv4-mapped IPv6"
    rc=0; run_in_env "$tdir" dns-set "::ffff:999.1.1.1" 2>/dev/null || rc=$?
    assert_eq "$rc" "4" "rejects invalid IPv4-mapped IPv6 with exit 4"

    # 2. dnsctl presets command
    out="$(run_in_env "$tdir" dnsctl presets)"
    assert_contains "$out" "cloudflare" "dnsctl presets lists cloudflare"
    assert_contains "$out" "8.8.8.8 8.8.4.4" "dnsctl presets lists google IPs"

    # 3. --no-verify and DNSCTL_TEST_DOMAIN
    MOCK_LOOKUP_FAIL=1 run_in_env "$tdir" dns-on --no-verify >/dev/null
    assert_eq "$([ -f "$tdir/root/run/resolvconf/interfaces/dnsctl" ] && echo on)" "on" "dns-on --no-verify succeeds even when lookup fails"
    run_in_env "$tdir" dns-off >/dev/null

    # 4. cmd_set config write failure rolls back active DNS
    run_in_env "$tdir" dns-set 1.1.1.1 >/dev/null
    run_in_env "$tdir" dns-on >/dev/null
    chmod 555 "$tdir/root/etc"
    rc=0; run_in_env "$tdir" dns-set 8.8.8.8 2>/dev/null || rc=$?
    chmod 755 "$tdir/root/etc"
    assert_eq "$rc" "10" "cmd_set config write failure exits 10"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dnsctl")" "1.1.1.1" "cmd_set config write failure rolls back active DNS to 1.1.1.1"
    run_in_env "$tdir" dns-off >/dev/null

    # 5. systemd-resolved backend (when openresolv & NetworkManager absent)
    rm -f "$tdir/bin/resolvconf" "$tdir/root/etc/resolvconf.conf"
    cat > "$tdir/bin/ip" <<'EOF'
#!/usr/bin/env bash
echo "default via 192.168.1.1 dev eth0 proto dhcp"
EOF
    cat > "$tdir/bin/resolvectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
STATE="${DNSCTL_ROOT}/run/mock_resolvectl_dns"
case "${1:-}" in
    status) exit 0 ;;
    dns) shift; iface="$1"; shift; echo "$iface:$*" > "$STATE"; exit 0 ;;
    revert) rm -f "$STATE"; exit 0 ;;
    query) [ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 1; exit 0 ;;
esac
EOF
    chmod +x "$tdir/bin/ip" "$tdir/bin/resolvectl"
    MOCK_NM_STATE=stopped run_in_env "$tdir" dns-on >/dev/null
    assert_eq "$([ -f "$tdir/root/run/dnsctl.resolved.state" ] && echo on)" "on" "systemd-resolved activates and writes state"
    out="$(MOCK_NM_STATE=stopped run_in_env "$tdir" dns-status)"
    assert_contains "$out" "Manager    : systemd-resolved" "dns-status reports systemd-resolved"
    MOCK_NM_STATE=stopped run_in_env "$tdir" dns-off >/dev/null
    assert_eq "$([ ! -f "$tdir/root/run/dnsctl.resolved.state" ] && echo off)" "off" "systemd-resolved dns-off cleans state"

    # 5b. systemd-resolved state write failure still reverts interface via resolvectl revert
    chmod 0555 "$tdir/root/run"
    rc=0; MOCK_NM_STATE=stopped run_in_env "$tdir" dns-on 2>/dev/null || rc=$?
    chmod 0755 "$tdir/root/run"
    assert_eq "$rc" "7" "systemd-resolved state write failure exits 7"
    assert_eq "$([ ! -f "$tdir/root/run/mock_resolvectl_dns" ] && echo reverted)" "reverted" "systemd-resolved state write failure reverts interface"

    # 6. Progressive backoff timing (< 4s on lookup failure with real sleep)
    local t0 t1 elapsed
    t0="$(date +%s)"
    rc=0; MOCK_FAST_SLEEP=0 MOCK_LOOKUP_FAIL=1 MOCK_NM_STATE=stopped run_in_env "$tdir" dns-on 2>/dev/null || rc=$?
    t1="$(date +%s)"
    elapsed=$((t1 - t0))
    assert_eq "$rc" "8" "systemd-resolved lookup failure exits 8"
    assert_eq "$((elapsed < 4))" "1" "lookup failure backoff completes in under 4s (took ${elapsed}s)"

    # 7. dns-on rejects positional server arguments (separate from dns-set)
    rc=0; run_in_env "$tdir" dns-on 9.9.9.9 2>/dev/null || rc=$?
    assert_eq "$rc" "1" "dns-on rejects positional server argument with exit 1"

    # 8. dns-status --fast skips lookup
    out="$(MOCK_NM_STATE=stopped run_in_env "$tdir" dns-status --fast)"
    assert_contains "$out" "Lookup     : skipped" "dns-status --fast reports Lookup : skipped"

    # 9. systemd-resolved route switch reverts old interface and applies to new interface
    cat > "$tdir/bin/resolvectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
STATE="${DNSCTL_ROOT}/run/mock_resolvectl_dns"
REVERT_LOG="${DNSCTL_ROOT}/run/mock_resolvectl_reverts"
case "${1:-}" in
    status) exit 0 ;;
    dns) shift; iface="$1"; shift; echo "$iface:$*" > "$STATE"; exit 0 ;;
    revert) echo "$2" >> "$REVERT_LOG"; rm -f "$STATE"; exit 0 ;;
    query) [ "${MOCK_LOOKUP_FAIL:-0}" = "1" ] && exit 1; exit 0 ;;
esac
EOF
    chmod +x "$tdir/bin/resolvectl"
    MOCK_NM_STATE=stopped run_in_env "$tdir" dns-on >/dev/null
    cat > "$tdir/bin/ip" <<'EOF'
#!/usr/bin/env bash
echo "default via 192.168.1.1 dev wlan0 proto dhcp"
EOF
    chmod +x "$tdir/bin/ip"
    MOCK_NM_STATE=stopped run_in_env "$tdir" dns-set 8.8.8.8 >/dev/null
    assert_contains "$(cat "$tdir/root/run/mock_resolvectl_reverts")" "eth0" "systemd-resolved route switch reverts old eth0"
    assert_contains "$(cat "$tdir/root/run/dnsctl.resolved.state")" "INTERFACE=wlan0" "systemd-resolved route switch updates state to wlan0"
    MOCK_NM_STATE=stopped run_in_env "$tdir" dns-off >/dev/null
}

test_resolver_and_signal_rollback() {
    local tdir rc=0
    tdir="$(setup_env res_sig)"

    # verify_lookup must not bypass system resolver via dig @$server
    cat > "$tdir/bin/dig" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/dig"
    rc=0; MOCK_LOOKUP_FAIL=1 run_in_env "$tdir" dns-on 2>/dev/null || rc=$?
    assert_eq "$rc" "8" "verify_lookup catches broken system resolver even when dig succeeds"
    rm -f "$tdir/bin/dig"

    # SIGTERM during cmd_set config write rolls back active DNS
    run_in_env "$tdir" dns-set 1.1.1.1 >/dev/null
    run_in_env "$tdir" dns-on >/dev/null
    cat > "$tdir/bin/mktemp" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == *dnsctl.conf.* ]]; then
    kill -TERM "$PPID"
    sleep 1
fi
exec /usr/bin/mktemp "$@"
EOF
    chmod +x "$tdir/bin/mktemp"
    rc=0; run_in_env "$tdir" dns-set 8.8.8.8 2>/dev/null || rc=$?
    rm -f "$tdir/bin/mktemp"
    assert_eq "$rc" "9" "SIGTERM during cmd_set config write exits 9"
    assert_contains "$(cat "$tdir/root/run/resolvconf/interfaces/dnsctl")" "1.1.1.1" "SIGTERM during cmd_set config write rolls back active DNS to 1.1.1.1"
}

test_root_installer_linux_only() {
    local tdir root_installer os out err rc curl_log
    tdir="$TMP_BASE/root_inst"
    root_installer="$REPO_DIR/../install"
    rm -rf "$tdir"
    mkdir -p "$tdir/stubbin" "$tdir/home"
    curl_log="$tdir/curl.called"

    # Failing curl stub proves non-Linux rejection performs zero downloads
    cat > "$tdir/stubbin/curl" <<EOF
#!/usr/bin/env bash
touch "$curl_log"
exit 99
EOF
    chmod +x "$tdir/stubbin/curl"

    # Local Linux invocation succeeds via root install script
    cat > "$tdir/stubbin/uname" <<'EOF'
#!/usr/bin/env bash
echo Linux
EOF
    chmod +x "$tdir/stubbin/uname"
    out="$(HOME="$tdir/home" PATH="$tdir/stubbin:/usr/bin:/bin" bash "$root_installer")"
    assert_eq "$([ -x "$tdir/home/.local/bin/dnsctl" ] && echo yes)" "yes" "root install works on Linux (local clone)"
    assert_eq "$([ ! -e "$curl_log" ] && echo clean)" "clean" "root install does not call curl for local Linux clone"
    assert_contains "$out" "Add $tdir/home/.local/bin to your PATH" "root install delegates cleanly to linux/install.sh"

    # Non-Linux OS values are rejected without downloads or filesystem writes
    for os in "MINGW64_NT-10.0" "MSYS_NT-10.0" "CYGWIN_NT-10.0" "Darwin" "FreeBSD" "unknown"; do
        rm -rf "$tdir/home" "$curl_log"
        mkdir -p "$tdir/home"
        cat > "$tdir/stubbin/uname" <<EOF
#!/usr/bin/env bash
echo "$os"
EOF
        chmod +x "$tdir/stubbin/uname"
        rc=0
        err="$(HOME="$tdir/home" PATH="$tdir/stubbin:/usr/bin:/bin" bash "$root_installer" 2>&1 >/dev/null)" || rc=$?
        assert_eq "$rc" "1" "root install rejects $os with exit 1"
        assert_contains "$err" "Error: Unsupported OS ($os). Only Linux is supported." "root install reports Linux-only error for $os"
        assert_eq "$([ ! -e "$curl_log" ] && [ -z "$(ls -A "$tdir/home")" ] && echo clean)" "clean" "root install makes no downloads or writes for $os"
    done
}

test_set_and_validation
test_config_recovery
test_idempotency_and_backends
test_rollback_and_retries
test_flock
test_status_unprivileged
test_nonroot_status_sbin_path
test_elevation_nomgr_help
test_install_uninstall
test_root_installer_linux_only
test_hardening_and_optimizations
test_resolver_and_signal_rollback

printf '\nResults: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
