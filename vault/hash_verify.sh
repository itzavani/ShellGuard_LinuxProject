#!/bin/bash
# =====================================================================
# hash_verify.sh <case_dir>
#
# Fingerprints every evidence file with SHA-256 — a cryptographic hash
# is a short code computed from a file's contents, such that changing
# even ONE character of the file produces a completely different hash.
# This is "chain of custody": later, anyone can re-run sha256sum on
# these files and compare against manifest.txt to PROVE nothing was
# altered after collection.
#
# To verify later:  cd <case_dir> && sha256sum -c manifest.txt
# =====================================================================

set -uo pipefail
CASE_DIR="$1"

cd "$CASE_DIR" || exit 1
sha256sum -- *.txt > manifest.txt 2>/dev/null
echo "[Vault] Manifest written: ${CASE_DIR}/manifest.txt"