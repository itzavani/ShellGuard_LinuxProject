#!/bin/bash
# =====================================================================
# simulate_attack.sh — FOR DEMO/TESTING ONLY
#
# Creates fake "Failed password" login records, one per second, so you
# can watch Sentinel detect and block an attack without needing a real
# attacker or a second machine.
#
# USAGE
#   ./simulate_attack.sh [IP]            writes to data/sample_auth.log
#                                        (pair with: ./sentinel.sh --source sample)
#   ./simulate_attack.sh --system [IP]   writes through the real system
#                                        logger (appears in auth.log / the
#                                        journal; pair with ./sentinel.sh,
#                                        i.e. auto mode, run with sudo)
#
# Default IP is 10.0.0.99.
# =====================================================================

SHELLGUARD_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SAMPLE_LOG="${SHELLGUARD_HOME}/data/sample_auth.log"

MODE="sample"
if [[ "${1:-}" == "--system" ]]; then
    MODE="system"
    shift
fi
IP="${1:-10.0.0.99}"

if [[ "$MODE" == "system" ]]; then
    command -v logger >/dev/null 2>&1 || { echo "ERROR: 'logger' command not found." >&2; exit 1; }
    echo "Simulating an attack from ${IP} through the system logger (tag: sshd)"
else
    echo "Simulating an attack from ${IP} against ${SAMPLE_LOG}"
fi
echo "(Press Ctrl+C to stop early)"

for i in $(seq 1 8); do
    if [[ "$MODE" == "system" ]]; then
        # logger adds the date, hostname and "sshd[pid]:" prefix itself,
        # so the line looks like a genuine sshd log entry.
        logger -p auth.info -t sshd "Failed password for root from ${IP} port $((4000+i)) ssh2"
    else
        echo "Nov 20 10:$(printf '%02d' "$i"):00 labserver sshd[$((1000+i))]: Failed password for root from ${IP} port $((4000+i)) ssh2" \
            >> "$SAMPLE_LOG"
    fi
    echo "  -> sent fake failed-login attempt #$i"
    sleep 1
done

echo "Done. Sentinel should have blocked ${IP} by now."
