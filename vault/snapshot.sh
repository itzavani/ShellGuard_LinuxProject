#!/bin/bash
# =====================================================================
# snapshot.sh — Vault's entry point: "take a photograph of the system,
# right now, and seal it so nobody can fake it later."
#
# Can be run two ways:
#   1) Manually, for testing:   ./vault/snapshot.sh manual-test
#   2) Automatically, by blocker.sh the instant an IP is blocked.
# =====================================================================

set -uo pipefail

VAULT_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CASE_NAME="${1:-manual-$(date +%Y%m%d-%H%M%S)}"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
CASE_DIR="${VAULT_HOME}/output/${CASE_NAME}_${TIMESTAMP}"

mkdir -p "$CASE_DIR"
echo "[Vault] Starting snapshot: ${CASE_NAME} -> ${CASE_DIR}"

# Run every module in vault/modules/, one at a time. Each one writes
# its own findings to its own text file — this is "modular design":
# one job per file, easy to test and explain individually.
for module in "${VAULT_HOME}"/modules/*.sh; do
    module_name=$(basename "$module" .sh)
    echo "[Vault]   running module: ${module_name}"
    bash "$module" > "${CASE_DIR}/${module_name}.txt" 2>&1
done

# Fingerprint every collected file (chain of custody — see hash_verify.sh)
"${VAULT_HOME}/hash_verify.sh" "$CASE_DIR"

# Merge everything into one readable report.
"${VAULT_HOME}/report_generator.sh" "$CASE_DIR" "$CASE_NAME"

echo "[Vault] Snapshot complete: ${CASE_DIR}/report.txt"
