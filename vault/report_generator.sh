#!/bin/bash
# report_generator.sh <case_dir> <case_name>
# Merges every module's output into one final, readable report.txt.

set -uo pipefail
CASE_DIR="$1"
CASE_NAME="$2"
REPORT="${CASE_DIR}/report.txt"

{
    echo "============================================="
    echo " ShellGuard / Vault Incident Report"
    echo "============================================="
    echo "Case name : ${CASE_NAME}"
    echo "Generated : $(date)"
    echo
    echo "--- Chain-of-custody manifest (SHA-256) ---"
    cat "${CASE_DIR}/manifest.txt" 2>/dev/null
    echo
    for f in "${CASE_DIR}"/*.txt; do
        base=$(basename "$f")
        [[ "$base" == "report.txt" || "$base" == "manifest.txt" ]] && continue
        echo "---------------------------------------------"
        echo " SECTION: ${base}"
        echo "---------------------------------------------"
        cat "$f"
        echo
    done
} > "$REPORT"

echo "[Vault] Report generated: ${REPORT}"