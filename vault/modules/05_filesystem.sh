#!/bin/bash
# Captures recently modified files — a sign of tampering.
# Syllabus: File management, File structures, security by file permissions.
echo "=== Files Modified in Last 24h (/etc, /tmp, /home) ==="
find /etc /tmp /home -xdev -type f -mtime -1 2>/dev/null | head -100

echo
echo "=== World-Writable Files in /etc (risky permissions) ==="
find /etc -xdev -type f -perm -0002 2>/dev/null
