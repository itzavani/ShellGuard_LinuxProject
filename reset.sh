#!/bin/bash
# =====================================================================
# reset.sh — wipe all runtime data so you can demo/test from scratch.
# Removes: failure counts, the blocklist, Vault snapshots, and any fake
# attack lines added to the sample log. Does NOT touch your config.
# (If you ever ran Sentinel with sudo, run this with sudo too — those
# files are then owned by root.)
# =====================================================================
SHELLGUARD_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

rm -f "${SHELLGUARD_HOME}/data/attempts.log" "${SHELLGUARD_HOME}/data/blocklist.log"
rm -rf "${SHELLGUARD_HOME}"/vault/output/*

cat > "${SHELLGUARD_HOME}/data/sample_auth.log" <<'EOF'
Nov 20 09:58:01 labserver sshd[991]: Accepted password for student from 192.168.1.10 port 51000 ssh2
Nov 20 09:58:40 labserver CRON[992]: pam_unix(cron:session): session opened for user root
EOF

echo "ShellGuard runtime data reset."
