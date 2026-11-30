#!/bin/bash
# Captures who is logged in now, and recent login history.
# Syllabus: User management.
echo "=== Currently Logged In (who) ==="
who
echo
echo "=== Last 20 Logins (last) ==="
last -n 20 2>/dev/null