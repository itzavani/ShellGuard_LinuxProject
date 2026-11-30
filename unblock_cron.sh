#!/bin/bash
# =====================================================================
# unblock-cron.sh — lifts expired bans automatically.
#
# WHY THIS EXISTS: detection isn't perfect. If a block were permanent,
# one mistaken block would lock someone out forever. Instead, a block
# automatically expires after BAN_DURATION_MIN minutes.
#
# HOW IT RUNS: this script does ONE check and then exits — it does not
# loop forever like sentinel.sh. You register it with Linux's `cron`
# scheduler to run automatically every 10 minutes:
#
#     crontab -e
#     then add this line (edit the path to match your setup):
#     */10 * * * * /full/path/to/ShellGuard/unblock-cron.sh >> /full/path/to/ShellGuard/data/cron.log 2>&1
#
# This IS the syllabus topic "job control / shell scripting for
# scheduled automation" in action.
# =====================================================================

set -uo pipefail

export SHELLGUARD_HOME
SHELLGUARD_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SHELLGUARD_HOME}/config/thresholds.conf"
source "${SHELLGUARD_HOME}/lib/blocker.sh"

BLOCKLIST_FILE="${SHELLGUARD_HOME}/data/blocklist.log"
[[ -f "$BLOCKLIST_FILE" ]] || exit 0

now=$(date +%s)
ban_seconds=$((BAN_DURATION_MIN * 60))

# Read the blocklist file line by line, splitting each line on commas.
while IFS=',' read -r ts ip status reason; do
    if [[ "$status" == "ACTIVE" ]]; then
        age=$((now - ts))
        if (( age >= ban_seconds )); then
            unblock_ip "$ip"
        fi
    fi
done < "$BLOCKLIST_FILE"
