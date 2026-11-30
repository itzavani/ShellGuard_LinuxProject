#!/bin/bash
# =====================================================================
# tracker.sh  —  "How many times has THIS IP failed recently?"
#
# We keep a simple text file, data/attempts.log, where every failed
# login is written as one line:
#       <timestamp_in_seconds>,<ip_address>
# Example:
#       1732091820,192.168.1.50
#
# Why seconds-since-1970 (called "epoch time") instead of a normal
# date like "20 Nov, 10:15am"? Because comparing two PLAIN NUMBERS
# ("is 1732091820 greater than 1732091760?") is trivial. Comparing
# human dates as text is messy and error-prone. `date +%s` gives us
# that number directly.
# =====================================================================

ATTEMPTS_FILE="${SHELLGUARD_HOME}/data/attempts.log"

# Write down "this IP failed, right now".
record_attempt() {
    local ip="$1"
    echo "$(date +%s),${ip}" >> "$ATTEMPTS_FILE"
}

# Count how many failures THIS IP has had in the last <window> seconds.
# This is the "sliding window" — only recent failures count, so a
# person who failed once last week and once today is NOT flagged.
count_recent_failures() {
    local ip="$1"
    local window="$2"
    local now cutoff
    now=$(date +%s)
    cutoff=$((now - window))     # anything older than this, ignore

    [[ -f "$ATTEMPTS_FILE" ]] || { echo 0; return; }

    # awk reads the file line by line. -F',' means "split each line on
    # commas" so $1 = timestamp, $2 = ip. We count lines where the
    # timestamp is recent enough AND the ip matches.
    awk -F',' -v ip="$ip" -v cutoff="$cutoff" \
        '$1 >= cutoff && $2 == ip { count++ } END { print count+0 }' \
        "$ATTEMPTS_FILE"
}

# Delete old records so this file doesn't grow forever if the system
# runs for days/weeks. This is the fix for the "unbounded memory/disk
# growth" problem — mention this in your report as a designed-in fix.
prune_attempts() {
    local window="$1"
    local now cutoff
    now=$(date +%s)
    cutoff=$((now - window))

    [[ -f "$ATTEMPTS_FILE" ]] || return

    local tmp
    tmp=$(mktemp)                 # safe temporary file
    awk -F',' -v cutoff="$cutoff" '$1 >= cutoff' "$ATTEMPTS_FILE" > "$tmp"
    mv "$tmp" "$ATTEMPTS_FILE"     # replace old file with the trimmed one
}