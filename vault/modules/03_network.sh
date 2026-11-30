#!/bin/bash
# Captures active network connections and listening ports — this is
# "Socket, Socket communications, TCP/UDP" and "Networking commands"
# from the syllabus, applied to a real security use case.
echo "=== Active Connections & Listening Ports ==="
if command -v ss >/dev/null 2>&1; then
    ss -tunap 2>/dev/null
else
    netstat -tunap 2>/dev/null
fi