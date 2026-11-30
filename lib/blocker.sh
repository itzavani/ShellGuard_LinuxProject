#!/bin/bash
# =====================================================================
# blocker.sh  —  "Block this IP, and tell Vault to take a snapshot."
#
# This is the file that connects our two modules together:
# the moment it blocks someone, its LAST line calls vault/snapshot.sh.
# That automatic hand-off is ShellGuard's main idea — ask yourself
# "did anyone have to remember to do this by hand?" Answer: no.
# =====================================================================

BLOCKLIST_FILE="${SHELLGUARD_HOME}/data/blocklist.log"
WHITELIST_FILE="${SHELLGUARD_HOME}/config/whitelist.conf"

# Check: is this IP on our "never block" safe-list?
is_whitelisted() {
    local ip="$1"
    # grep -v '^#|^$'  = ignore comment lines and blank lines
    # grep -qx          = "quietly check for an EXACT, whole-line match"
    grep -vE '^\s*#|^\s*$' "$WHITELIST_FILE" | grep -qx "$ip"
}

# Check: have we already blocked this IP? (avoid duplicate work)
is_already_blocked() {
    local ip="$1"
    [[ -f "$BLOCKLIST_FILE" ]] || return 1
    grep -q ",${ip},ACTIVE" "$BLOCKLIST_FILE"
}

block_ip() {
    local ip="$1"
    local reason="$2"

    if is_whitelisted "$ip"; then
        echo "[SKIP] $ip is on the whitelist — not blocking."
        return 0
    fi
    if is_already_blocked "$ip"; then
        return 0   # nothing new to do
    fi

    # ---- THE ACTUAL BLOCKING STEP ----
    if [[ "$DRY_RUN" == "1" ]]; then
        # Safe mode: print what WOULD happen. No real firewall change.
        # This is what you use for your classroom/viva demo.
        echo "[DRY-RUN] Would run firewall command to block: $ip"
    else
        # Live mode: actually change the firewall. Needs sudo, and
        # should only be done inside a disposable test VM.
        if command -v ufw >/dev/null 2>&1; then
            sudo ufw deny from "$ip" to any
        else
            sudo iptables -A INPUT -s "$ip" -j DROP
        fi
    fi

    local ts
    ts=$(date +%s)
    echo "${ts},${ip},ACTIVE,${reason}" >> "$BLOCKLIST_FILE"
    echo "[BLOCKED] $ip — $reason"

    # ---- AUTOMATIC HAND-OFF TO VAULT (the project's core idea) ----
    # We run it with "&" so Sentinel's watcher loop is not paused while
    # Vault is busy collecting evidence — detection keeps running live.
    "${SHELLGUARD_HOME}/vault/snapshot.sh" "auto-block-${ip}" &
}

# Lift a block once it has expired (called by unblock-cron.sh).
unblock_ip() {
    local ip="$1"

    if [[ "$DRY_RUN" == "1" ]]; then
        echo "[DRY-RUN] Would unblock: $ip"
    else
        if command -v ufw >/dev/null 2>&1; then
            sudo ufw delete deny from "$ip" to any
        else
            sudo iptables -D INPUT -s "$ip" -j DROP
        fi
    fi

    # Mark the record as EXPIRED instead of deleting it — this keeps a
    # full audit trail of everything that ever happened.
    local tmp
    tmp=$(mktemp)
    awk -F',' -v ip="$ip" 'BEGIN{OFS=","} { if ($2==ip && $3=="ACTIVE") $3="EXPIRED"; print }' \
        "$BLOCKLIST_FILE" > "$tmp"
    mv "$tmp" "$BLOCKLIST_FILE"
    echo "[UNBLOCKED] $ip"
}