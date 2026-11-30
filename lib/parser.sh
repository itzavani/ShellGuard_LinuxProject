#!/bin/bash
# =====================================================================
# parser.sh  —  "Can you find the attacker's IP address in this line?"
#
# This file is never run by itself. sentinel.sh loads it with `source`
# so it can call the function defined below.
#
# WHAT A REAL LOG LINE LOOKS LIKE (from /var/log/auth.log):
#   Nov 20 10:15:02 server sshd[1234]: Failed password for root
#   from 192.168.1.50 port 4444 ssh2
#
# We only care about ONE thing from that whole line: the IP address
# after the word "from". grep finds the RIGHT LINES; awk/grep -o pulls
# OUT the specific piece of text we want.
# =====================================================================

parse_failed_ip() {
    local line="$1"          # the single log line we were given
    local ip=""

    # grep -q  = "quietly check: does this line match the pattern?"
    #            (prints nothing, just returns true/false)
    # We treat two kinds of lines as a failed login attempt:
    #   1) "Failed password for <user>"   -> wrong password, valid username
    #   2) "Invalid user <user>"          -> username doesn't even exist
    if echo "$line" | grep -qE "sshd.*Failed password" ||
       echo "$line" | grep -qE "sshd.*Invalid user"; then

        # grep -oE "pattern"  = print ONLY the matching part of the line,
        # not the whole line. Our pattern looks for "from" followed by
        # an IPv4 address (four number-groups separated by dots).
        ip=$(echo "$line" | grep -oE "from [0-9]{1,3}(\.[0-9]{1,3}){3}" | awk '{print $2}')
    fi

    if [[ -n "$ip" ]]; then
        echo "$ip"   # send the IP back to whoever called this function
        return 0
    fi
    return 1   # this line was not a failed login — ignore it
}