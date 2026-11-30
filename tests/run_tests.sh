#!/bin/bash
# =====================================================================
# run_tests.sh — automatic test suite for ShellGuard.
#
#   Run it:   ./tests/run_tests.sh
#
# Every test feeds KNOWN input to a script and checks for the KNOWN
# correct output, then prints PASS or FAIL. All tests run inside a
# throwaway copy of the project (a temp folder), so your real data/,
# config/ and vault/output/ are never touched. No sudo needed.
# =====================================================================

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0

# check <description> <command...>   -> runs the command; success = PASS
check() {
    local desc="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo "  [PASS] $desc"; PASS=$((PASS+1))
    else
        echo "  [FAIL] $desc"; FAIL=$((FAIL+1))
    fi
}

# fresh_copy -> a clean copy of the project in $TMP/p with no runtime data
fresh_copy() {
    rm -rf "$TMP/p"
    cp -r "$ROOT" "$TMP/p"
    rm -f "$TMP/p"/data/attempts.log "$TMP/p"/data/blocklist.log
    rm -rf "$TMP/p"/vault/output/*
}

has()  { grep -q -- "$2" <<< "$1"; }       # has "text" "pattern"
lacks() { ! grep -q -- "$2" <<< "$1"; }

echo "=============================================="
echo " ShellGuard test suite"
echo "=============================================="

# ---------------------------------------------------------------------
echo
echo "1. PARSER — does it find the attacker's IP in a log line?"
fresh_copy
parse() { ( source "$TMP/p/lib/parser.sh"; parse_failed_ip "$1" ); }
check "'Failed password' line -> 192.168.1.50" \
    test "$(parse 'Nov 20 10:15:02 host sshd[1]: Failed password for root from 192.168.1.50 port 4444 ssh2')" = "192.168.1.50"
check "'Invalid user' line -> 10.0.0.5" \
    test "$(parse 'Nov 20 10:15:02 host sshd[1]: Invalid user admin from 10.0.0.5 port 5555')" = "10.0.0.5"
check "newer 'sshd-session' process name -> 10.9.9.9" \
    test "$(parse 'Nov 28 10:00:01 kali sshd-session[7]: Failed password for root from 10.9.9.9 port 1 ssh2')" = "10.9.9.9"
check "'Accepted password' (successful login) -> ignored" \
    test -z "$(parse 'Nov 20 10:15:02 host sshd[1]: Accepted password for bob from 192.168.1.9 port 22 ssh2')"
check "unrelated CRON line -> ignored" \
    test -z "$(parse 'Nov 20 10:15:02 host CRON[9]: session opened for user root')"

# ---------------------------------------------------------------------
echo
echo "2. TRACKER — sliding-window failure counting"
fresh_copy
track() { ( export SHELLGUARD_HOME="$TMP/p"; source "$TMP/p/lib/tracker.sh"; "$@" ); }
for i in 1 2 3; do track record_attempt 1.1.1.1; done
track record_attempt 2.2.2.2
echo "$(( $(date +%s) - 300 )),1.1.1.1" >> "$TMP/p/data/attempts.log"   # an OLD failure
check "3 recent failures counted for 1.1.1.1 (old one ignored)" \
    test "$(track count_recent_failures 1.1.1.1 60)" = "3"
check "other IP 2.2.2.2 counted separately (1)" \
    test "$(track count_recent_failures 2.2.2.2 60)" = "1"
check "unknown IP has 0 failures" \
    test "$(track count_recent_failures 9.9.9.9 60)" = "0"
track prune_attempts 60
check "prune removes the old record (4 lines -> 4 recent kept)" \
    test "$(wc -l < "$TMP/p/data/attempts.log")" = "4"
check "after prune, old record is gone" \
    lacks "$(cat "$TMP/p/data/attempts.log")" "^$(( $(date +%s) - 300 ))"

# ---------------------------------------------------------------------
echo
echo "3. SENTINEL END-TO-END — replaying test logs (DRY-RUN mode)"
run_sentinel() { fresh_copy; OUT="$("$TMP/p/sentinel.sh" --replay "$ROOT/tests/data/$1" 2>&1)"; }

run_sentinel normal_activity.log
check "normal_activity.log -> nothing watched, nothing blocked" \
    lacks "$OUT" "\[WATCH\]"

run_sentinel below_threshold.log
check "below_threshold.log (4 fails) -> counted 4/5" has "$OUT" "4/5"
check "below_threshold.log -> NOT blocked" lacks "$OUT" "\[BLOCKED\]"

run_sentinel single_attacker.log
check "single_attacker.log -> 10.0.0.99 BLOCKED" has "$OUT" "\[BLOCKED\] 10.0.0.99"
check "single_attacker.log -> DRY-RUN message shown (no real firewall)" has "$OUT" "\[DRY-RUN\]"
check "single_attacker.log -> blocklist has an ACTIVE entry" \
    grep -q ",10.0.0.99,ACTIVE" "$TMP/p/data/blocklist.log"
check "single_attacker.log -> Vault snapshot report created automatically" \
    bash -c "ls $TMP/p/vault/output/auto-block-10.0.0.99_*/report.txt"
check "single_attacker.log -> Vault manifest created" \
    bash -c "ls $TMP/p/vault/output/auto-block-10.0.0.99_*/manifest.txt"

run_sentinel invalid_user.log
check "invalid_user.log -> 172.16.0.5 BLOCKED" has "$OUT" "\[BLOCKED\] 172.16.0.5"

run_sentinel sshd_session_format.log
check "sshd_session_format.log (new OpenSSH name) -> 10.9.9.9 BLOCKED" has "$OUT" "\[BLOCKED\] 10.9.9.9"

run_sentinel whitelisted.log
check "whitelisted.log -> 127.0.0.1 skipped (whitelist)" has "$OUT" "\[SKIP\] 127.0.0.1"
check "whitelisted.log -> never blocked" lacks "$OUT" "\[BLOCKED\]"

run_sentinel multi_attacker.log
check "multi_attacker.log -> 10.0.0.60 BLOCKED (7 fails)" has "$OUT" "\[BLOCKED\] 10.0.0.60"
check "multi_attacker.log -> 10.0.0.50 BLOCKED (6 fails)" has "$OUT" "\[BLOCKED\] 10.0.0.50"
check "multi_attacker.log -> 10.0.0.70 NOT blocked (2 fails)" lacks "$OUT" "\[BLOCKED\] 10.0.0.70"

# ---------------------------------------------------------------------
echo
echo "4. UNBLOCK — bans expire automatically"
fresh_copy
echo "1,10.5.5.5,ACTIVE,old test ban" > "$TMP/p/data/blocklist.log"      # timestamp 1970 = very old
echo "$(date +%s),10.6.6.6,ACTIVE,fresh ban" >> "$TMP/p/data/blocklist.log"
"$TMP/p/unblock-cron.sh" >/dev/null 2>&1
check "old ban (10.5.5.5) marked EXPIRED" grep -q ",10.5.5.5,EXPIRED" "$TMP/p/data/blocklist.log"
check "fresh ban (10.6.6.6) still ACTIVE"  grep -q ",10.6.6.6,ACTIVE"  "$TMP/p/data/blocklist.log"

# ---------------------------------------------------------------------
echo
echo "5. VAULT — evidence snapshot + tamper detection"
fresh_copy
"$TMP/p/vault/snapshot.sh" test-case >/dev/null 2>&1
CASE="$(ls -d "$TMP"/p/vault/output/test-case_* 2>/dev/null | head -1)"
check "snapshot folder created" test -d "$CASE"
check "all 6 evidence files created" test "$(ls "$CASE"/0*.txt 2>/dev/null | wc -l)" = "6"
check "report.txt created" test -s "$CASE/report.txt"
check "hash manifest verifies (sha256sum -c) on untouched evidence" \
    bash -c "cd '$CASE' && sha256sum -c manifest.txt"
echo "tampered!" >> "$CASE/01_system_info.txt"
check "hash manifest DETECTS tampering after a file is modified" \
    bash -c "cd '$CASE' && ! sha256sum -c manifest.txt"

# ---------------------------------------------------------------------
echo
echo "6. PASSWORD TESTER"
fresh_copy
pw() { echo "$1" | "$TMP/p/extras/password_tester.sh" 2>&1; }
check "'abc' -> WEAK"                   has "$(pw 'abc')" "WEAK"
check "'Passw0rd' -> MODERATE"          has "$(pw 'Passw0rd')" "MODERATE"
check "'Str0ng!Pass2026' -> STRONG"     has "$(pw 'Str0ng!Pass2026')" "STRONG"

# ---------------------------------------------------------------------
echo
echo "7. ACL / PERMISSIONS AUDITOR"
mkdir -p "$TMP/acl"; touch "$TMP/acl/safe.txt" "$TMP/acl/risky.txt"
chmod 644 "$TMP/acl/safe.txt"; chmod 666 "$TMP/acl/risky.txt"
OUT="$("$TMP/p/extras/acl_audit.sh" "$TMP/acl" 2>&1)"
check "world-writable risky.txt flagged"      has "$OUT" "risky.txt"
check "safe.txt (644) not flagged"            lacks "$OUT" "safe.txt"

# ---------------------------------------------------------------------
echo
echo "8. PORT SCANNER (with a pretend 'ss' command showing ports 22 and 4444)"
mkdir -p "$TMP/fakebin"
cat > "$TMP/fakebin/ss" <<'EOF'
#!/bin/bash
echo "tcp LISTEN 0 128 0.0.0.0:22   0.0.0.0:*"
echo "tcp LISTEN 0 128 0.0.0.0:4444 0.0.0.0:*"
EOF
chmod +x "$TMP/fakebin/ss"
OUT="$(PATH="$TMP/fakebin:$PATH" "$TMP/p/extras/port_scanner.sh" 2>&1)"
check "port 22 reported OK (approved)"     has "$OUT" "\[OK\] *Port 22"
check "port 4444 reported HIDDEN"          has "$OUT" "\[HIDDEN\] *Port 4444"

# ---------------------------------------------------------------------
echo
echo "=============================================="
echo " RESULT: ${PASS} passed, ${FAIL} failed"
echo "=============================================="
[[ $FAIL -eq 0 ]]