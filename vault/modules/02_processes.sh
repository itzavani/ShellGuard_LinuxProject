#!/bin/bash
# Captures every running process — this is the Linux "process table"
# (syllabus: Process and Process Structure, Viewing processes).
#
# LIMITATION (mention this honestly in your report/viva): this trusts
# `ps`, which reads from the kernel through the normal /proc interface.
# A kernel-level rootkit could make `ps` lie — that's out of scope for
# a shell-scripting project and needs specialized tools instead.
echo "=== Running Processes (sorted by CPU usage) ==="
ps aux --sort=-%cpu