#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh
# Log Enrichment (CMDB + Threat Intel) — full PoC test suite
#
# Runs all five scripts in sequence:
#   01_data_preparation.sh             Tasks 1.1–1.3
#   02_lookup_table_config.sh          Tasks 2.1–2.3
#   03_enrichment_pipeline_config.sh   Tasks 3.1–3.6
#   04_inspection_destination_route.sh Tasks 4.1–4.3
#   05_enrichment_validation.sh        Tasks 5.1–5.5
#
# Usage:
#   ./run_all_tests.sh              Run all scripts
#   ./run_all_tests.sh --from 3     Start from script 03
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

FROM=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from) FROM="${2}"; shift 2 ;;
    *) echo "[ERROR] Unknown argument: $1"; exit 1 ;;
  esac
done

SCRIPTS=(
  "01_data_preparation.sh"
  "02_lookup_table_config.sh"
  "03_enrichment_pipeline_config.sh"
  "04_inspection_destination_route.sh"
  "05_enrichment_validation.sh"
)

PASS_SCRIPTS=0
FAIL_SCRIPTS=0
SKIP_SCRIPTS=0

echo "========================================================"
echo " Log Enrichment (CMDB + Threat Intel) — PoC Test Suite"
echo "========================================================"
echo ""

for i in "${!SCRIPTS[@]}"; do
  SCRIPT_NUM=$((i + 1))
  SCRIPT="${SCRIPTS[$i]}"
  SCRIPT_PATH="${SCRIPT_DIR}/${SCRIPT}"

  if [[ $SCRIPT_NUM -lt $FROM ]]; then
    echo "[$SCRIPT_NUM/${#SCRIPTS[@]}] SKIPPED (--from ${FROM}): ${SCRIPT}"
    SKIP_SCRIPTS=$((SKIP_SCRIPTS + 1))
    continue
  fi

  echo "[$SCRIPT_NUM/${#SCRIPTS[@]}] Running: ${SCRIPT}"
  echo "--------------------------------------------------------"

  if bash "${SCRIPT_PATH}"; then
    echo "--------------------------------------------------------"
    echo "[$SCRIPT_NUM/${#SCRIPTS[@]}] PASSED: ${SCRIPT}"
    PASS_SCRIPTS=$((PASS_SCRIPTS + 1))
  else
    echo "--------------------------------------------------------"
    echo "[$SCRIPT_NUM/${#SCRIPTS[@]}] FAILED: ${SCRIPT}"
    FAIL_SCRIPTS=$((FAIL_SCRIPTS + 1))
    echo ""
    echo "[ERROR] Script failed — stopping suite."
    echo "        Fix the issue above, then re-run with: ./run_all_tests.sh --from ${SCRIPT_NUM}"
    break
  fi
  echo ""
done

echo "========================================================"
echo " Suite Results: ${PASS_SCRIPTS} passed | ${FAIL_SCRIPTS} failed | ${SKIP_SCRIPTS} skipped"
echo "========================================================"

[[ "$FAIL_SCRIPTS" -eq 0 ]] && exit 0 || exit 1
