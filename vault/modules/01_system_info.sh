#!/bin/bash
# Captures basic system identity. Simple viewing commands — no logic.
echo "=== Hostname ==="
hostname
echo
echo "=== Kernel / OS version (uname -a) ==="
uname -a
echo
echo "=== How long the system has been running (uptime) ==="
uptime
echo
echo "=== Snapshot taken at ==="
date
