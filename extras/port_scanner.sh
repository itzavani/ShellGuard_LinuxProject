#!/bin/bash
# =====================================================================
# port_scanner.sh — syllabus topic: "Security Measures in Linux —
# Close Hidden Ports" (Module III).
#
# A "hidden port" (in a student-project sense) means: a port that is
# LISTENING for connections but is NOT on our list of expected/approved
# ports. This often happens when malware opens a backdoor, or when
# a service was installed and forgotten about.
#
# Run it on its own:
#       ./extras/port_scanner.sh
# =====================================================================

EXTRAS_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KNOWN_PORTS_FILE="${EXTRAS_HOME}/config/known_ports.conf"

echo "=== ShellGuard Hidden Port Scanner ==="
echo "Checking which ports are listening, against the approved list..."
echo

# ss -tulnp : -t=TCP -u=UDP -l=listening only -n=numeric -p=show process
# We use `ss` because it's the modern replacement for `netstat` and is
# installed by default on almost every current Linux distribution.
# netstat is kept as a fallback for older/minimal systems that don't
# have `ss` (e.g. a bare container) — same idea, older tool.
if command -v ss >/dev/null 2>&1; then
    # Pull out just the local port number from each listening line.
    # awk '{print $5}' grabs the 5th column (the local address:port),
    # then we keep only what's after the last colon (the port number
    # itself — this also correctly handles IPv6 addresses).
    listening_ports=$(ss -tulnH 2>/dev/null | awk '{print $5}' | sed -E 's/.*:([0-9]+)$/\1/' | sort -un)
elif command -v netstat >/dev/null 2>&1; then
    listening_ports=$(netstat -tuln 2>/dev/null | grep LISTEN | awk '{print $4}' | sed -E 's/.*:([0-9]+)$/\1/' | sort -un)
else
    echo "ERROR: Neither 'ss' nor 'netstat' is available on this system." >&2
    echo "       Install iproute2 (for ss) or net-tools (for netstat)." >&2
    exit 1
fi

if [[ -z "$listening_ports" ]]; then
    echo "No listening ports detected (or insufficient permissions to see them)."
    exit 0
fi

found_hidden=0
while read -r port; do
    [[ -z "$port" ]] && continue
    if grep -qx "$port" "$KNOWN_PORTS_FILE" 2>/dev/null; then
        echo "[OK]      Port $port is on the approved list."
    else
        echo "[HIDDEN]  Port $port is listening but NOT on the approved list!"
        found_hidden=1
    fi
done <<< "$listening_ports"

echo
if (( found_hidden )); then
    echo "Result: One or more unexpected/hidden ports were found."
    echo "Action: Investigate what's using them (ss -tulnp), and if it's"
    echo "        not supposed to be running, stop the service or add"
    echo "        the port to config/known_ports.conf if it IS legitimate."
else
    echo "Result: All listening ports are expected. Nothing suspicious found."
fi
