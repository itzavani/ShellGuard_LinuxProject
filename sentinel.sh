#!/bin/bash
# =====================================================================
# sentinel.sh — MAIN ENTRY POINT for brute-force detection & blocking
#
# USAGE
#   ./sentinel.sh                     watch the best available log (auto)
#   ./sentinel.sh --source sample     watch data/sample_auth.log (demo)
#   ./sentinel.sh --source journal    watch the systemd journal (Kali)
#   ./sentinel.sh --source file       watch /var/log/auth.log
#   ./sentinel.sh --replay FILE       read FILE once, then exit (testing)
#   ./sentinel.sh --live              really change the firewall
#                                     (default is safe DRY-RUN mode)
#   Stop it with Ctrl+C.
#
# WHAT THIS SCRIPT DOES, IN ONE SENTENCE:
#   Watch the login log forever; every time an IP fails too many times
#   too fast, block it and ask Vault to save evidence.
# =====================================================================

set -uo pipefail
#   -u : treat using an unset variable as an error (catches typos early)
#   -o pipefail : if any command in a pipe (cmd1 | cmd2) fails, the
#                 whole pipe reports failure

export SHELLGUARD_HOME
SHELLGUARD_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---------------------------------------------------------------------
# STEP 1: read command-line options (before loading the config, so the
# command line wins over the config file).
# $1, $2 ... are the words typed after the script name. `shift` removes
# the first one so the loop can look at the next.
# ---------------------------------------------------------------------
REPLAY_FILE=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --source) LOG_SOURCE="${2:-auto}"; shift 2 ;;
        --replay) REPLAY_FILE="${2:-}"; LOG_SOURCE="replay"; shift 2 ;;
        --live)   DRY_RUN=0; shift ;;
        -h|--help) sed -n '2,17p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) echo "Unknown option: $1 (try --help)" >&2; exit 1 ;;
    esac
done

# `source file.sh` runs that file's code in THIS script's context, so
# every variable and function it defines becomes available here too.
source "${SHELLGUARD_HOME}/config/thresholds.conf"
source "${SHELLGUARD_HOME}/lib/parser.sh"
source "${SHELLGUARD_HOME}/lib/tracker.sh"
source "${SHELLGUARD_HOME}/lib/blocker.sh"

mkdir -p "${SHELLGUARD_HOME}/data"
touch "${SHELLGUARD_HOME}/data/attempts.log" "${SHELLGUARD_HOME}/data/blocklist.log"

SAMPLE_LOG="${SHELLGUARD_HOME}/data/sample_auth.log"

# ---------------------------------------------------------------------
# STEP 2: decide where the login records come from.
# On Kali, /var/log/auth.log often does not exist (no rsyslog), so in
# "auto" mode we fall back to the systemd journal, which always exists.
# ---------------------------------------------------------------------

# Can this user read the system journal? (root, or in adm /
# systemd-journal group.) Without this, journalctl would show nothing.
can_read_journal() {
    command -v journalctl >/dev/null 2>&1 || return 1
    [[ $EUID -eq 0 ]] && return 0
    id -nG | tr ' ' '\n' | grep -qxE 'adm|systemd-journal'
}

if [[ "$LOG_SOURCE" == "auto" ]]; then
    if [[ -r "$AUTH_LOG" ]]; then
        LOG_SOURCE="file"
    elif can_read_journal; then
        LOG_SOURCE="journal"
    else
        echo "[INFO] No readable auth.log and no journal access — using the sample log."
        LOG_SOURCE="sample"
    fi
fi

# The "feed" is a function that prints login-log lines to the screen
# (stdout). Everything below the pipe reads those lines, one at a time.
case "$LOG_SOURCE" in
    file)
        [[ -r "$AUTH_LOG" ]] || { echo "ERROR: cannot read ${AUTH_LOG} (try sudo, or --source journal)" >&2; exit 1; }
        SOURCE_DESC="$AUTH_LOG"
        feed() { tail -n 0 -F "$AUTH_LOG" 2>/dev/null; } ;;
    journal)
        can_read_journal || { echo "ERROR: no journal access (run with sudo, or add your user to the adm group)" >&2; exit 1; }
        SOURCE_DESC="systemd journal (sshd messages)"
        # -t sshd -t sshd-session : only messages tagged by the SSH server
        #   (newer OpenSSH versions name the process sshd-session)
        # -f -n 0 : follow new entries only    -o short : classic syslog-like lines
        feed() { journalctl -t sshd -t sshd-session -f -n 0 -o short --no-pager 2>/dev/null; } ;;
    sample)
        SOURCE_DESC="$SAMPLE_LOG (demo log)"
        feed() { tail -n 0 -F "$SAMPLE_LOG" 2>/dev/null; } ;;
    replay)
        [[ -r "$REPLAY_FILE" ]] || { echo "ERROR: replay file '${REPLAY_FILE}' not found" >&2; exit 1; }
        SOURCE_DESC="$REPLAY_FILE (replayed once, then exit)"
        feed() { cat "$REPLAY_FILE"; } ;;
    *)
        echo "ERROR: unknown log source '${LOG_SOURCE}' (use auto|file|journal|sample)" >&2; exit 1 ;;
esac

echo "============================================================"
echo " ShellGuard / Sentinel started"
echo " Watching     : ${SOURCE_DESC}"
echo " Threshold    : ${MAX_FAILS} failures within ${WINDOW_SECONDS}s -> block"
echo " Mode         : $([[ "$DRY_RUN" == "1" ]] && echo "DRY-RUN (safe demo mode)" || echo "LIVE (real firewall changes)")"
echo "============================================================"

loop_count=0

# feed | { while read ...; done; wait; }
#   Each line printed by feed() is handed to the loop, one at a time.
#   `wait` after the loop makes the script wait for the background Vault
#   snapshots to finish before exiting (matters for --replay).
feed | {
    while read -r line; do

        ip=$(parse_failed_ip "$line") || continue   # not a failed login? skip it

        record_attempt "$ip"
        fails=$(count_recent_failures "$ip" "$WINDOW_SECONDS")
        echo "[WATCH] $ip -> ${fails}/${MAX_FAILS} failures in the last ${WINDOW_SECONDS}s"

        if (( fails >= MAX_FAILS )); then
            block_ip "$ip" "${fails} failed SSH logins in ${WINDOW_SECONDS}s"
        fi

        # Prune old records every 50 lines, not every line (cheaper).
        loop_count=$((loop_count + 1))
        if (( loop_count % 50 == 0 )); then
            prune_attempts "$WINDOW_SECONDS"
        fi
    done
    wait
}
