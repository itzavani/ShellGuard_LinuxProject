#!/bin/bash
# Captures scheduled tasks (cron jobs) for every user — attackers
# sometimes plant a hidden cron job to regain access later.
# Syllabus: job control, shell scripting for automation.
echo "=== Cron Jobs (all users) ==="
for user in $(cut -f1 -d: /etc/passwd); do
    crontab -l -u "$user" 2>/dev/null | sed "s/^/[$user] /"
done