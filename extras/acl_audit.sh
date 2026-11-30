#!/bin/bash
# =====================================================================
# acl_audit.sh — syllabus topics: "security by file permissions"
# (Module I) and "Permissions and Access Control Lists" (Module III).
#
# Scans a target directory (default: /etc) and flags files whose
# permissions are risky:
#   - world-writable (anyone can modify them — a classic weakness)
#   - world-writable AND owned by root (even worse: a non-root user
#     could edit a file that root-owned processes will later read)
#
# Run it on its own:
#       ./extras/acl_audit.sh /etc
# =====================================================================

TARGET_DIR="${1:-/etc}"

echo "=== ShellGuard Permissions / ACL Auditor ==="
echo "Scanning: ${TARGET_DIR}"
echo

if [[ ! -d "$TARGET_DIR" ]]; then
    echo "ERROR: '$TARGET_DIR' is not a directory." >&2
    exit 1
fi

# find -perm -0002  : find files where the "write" bit for OTHERS is
# set — i.e. anyone on the system can modify them, regardless of
# owner or group. -xdev stops it wandering into other mounted drives.
echo "--- World-writable files (anyone can edit these) ---"
world_writable=$(find "$TARGET_DIR" -xdev -type f -perm -0002 2>/dev/null)

if [[ -z "$world_writable" ]]; then
    echo "None found. Good."
else
    echo "$world_writable" | while read -r f; do
        owner=$(stat -c '%U' "$f" 2>/dev/null)
        perms=$(stat -c '%A' "$f" 2>/dev/null)
        if [[ "$owner" == "root" ]]; then
            echo "[HIGH RISK] $f  (owner: root, perms: $perms) — root-owned file anyone can edit"
        else
            echo "[RISK]      $f  (owner: $owner, perms: $perms)"
        fi
    done
fi

echo
echo "--- Suggested fix ---"
echo "Remove world-write access from a flagged file with:"
echo "    chmod o-w <file>"
echo
echo "To grant access to a SPECIFIC user instead of 'everyone' (the"
echo "proper Access Control List approach, instead of loose permissions),"
echo "use setfacl (if installed):"
echo "    setfacl -m u:<username>:rw <file>"
echo "    getfacl <file>        # view the ACL you just set"
