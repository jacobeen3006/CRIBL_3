#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh
# Runs all log-schema-normalisation scripts in sequence.
# Usage:
#   ./run_all_tests.sh            # run all scripts (01–05)
#   ./run_all_tests.sh --from 3   # resume from script 03 onwards
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

FROM=1
if [[ "${1:-}" == "--from" && -n "${2:-}" ]]; then
  FROM="$2"
  shift 2
fi

SCRIPTS=(
  "01_environment_prep.sh"
  "02_pipeline_config.sh"
  "03_validation_destination.sh"
  "04_source_route_config.sh"
  "05_schema_validation.sh"
)

PASS=0; FAIL=0; SKIP=0

for SCRIPT in "${SCRIPTS[@]}"; do
  # Extract script number
  NUM=$(echo "$SCRIPT" | grep -o '^[0-9]*')
  if [[ "$NUM" -lt "$FROM" ]]; then
    echo "[SKIP] ${SCRIPT} (before --from ${FROM})"
    ((SKIP++))
    continue
  fi

  SCRIPT_PATH="${SCRIPT_DIR}/${SCRIPT}"
  if [[ ! -f "$SCRIPT_PATH" ]]; then
    echo "[WARN] ${SCRIPT} not found — skipping"
    ((SKIP++))
    continue
  fi

  echo ""
  echo "============================================================"
  echo "  Running: ${SCRIPT}"
  echo "============================================================"
  if bash "$SCRIPT_PATH"; then
    echo "  [DONE] ${SCRIPT} completed successfully"
    ((PASS++))
  else
    RC=$?
    echo "  [FAIL] ${SCRIPT} exited with code ${RC}"
    ((FAIL++))
    echo ""
    read -rp "  Script failed. Continue with remaining scripts? [y/N] " CONT
    [[ "${CONT,,}" == "y" ]] || { echo "Aborting."; exit 1; }
  fi
done

echo ""
echo "============================================================"
echo "  log-schema-normalisation: ${PASS} passed, ${FAIL} failed, ${SKIP} skipped"
echo "============================================================"
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
