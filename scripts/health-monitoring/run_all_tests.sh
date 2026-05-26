#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh — Cribl Health Monitoring test suite runner
#
# Runs all health monitoring test scripts in sequence.
# Usage:
#   ./run_all_tests.sh              # full interactive run
#   ./run_all_tests.sh --dry-run    # print steps without executing
#
# Pre-requisites on target workstation:
#   - bash 4+, curl, jq
#   - config.env copied from config.env.example and filled in
#   - Target Cribl instance reachable from this workstation
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=false

for arg in "$@"; do
  [[ "$arg" == "--dry-run" ]] && DRY_RUN=true
done

run_script() {
  local script="$1"
  local label="$2"
  echo ""
  echo "============================================================"
  echo "  ${label}"
  echo "============================================================"

  if [[ "$DRY_RUN" == "true" ]]; then
    echo "  [DRY-RUN] Would execute: ${script}"
    return 0
  fi

  bash "${SCRIPT_DIR}/${script}"
}

echo "============================================================"
echo "  Cribl Health Monitoring — Full Test Suite"
[[ "$DRY_RUN" == "true" ]] && echo "  Mode: DRY-RUN (no scripts will execute)"
echo "============================================================"

# Verify config.env exists
if [[ "$DRY_RUN" == "false" && ! -f "${SCRIPT_DIR}/config.env" ]]; then
  echo ""
  echo "[ERROR] config.env not found in ${SCRIPT_DIR}"
  echo "        Copy config.env.example to config.env and fill in all values."
  exit 1
fi

# Verify required tools
if [[ "$DRY_RUN" == "false" ]]; then
  for tool in curl jq; do
    if ! command -v "$tool" &>/dev/null; then
      echo "[ERROR] Required tool not found: ${tool}"
      exit 1
    fi
  done
  echo "[INFO] Prerequisites: curl and jq found"
fi

SUITE_PASS=0; SUITE_FAIL=0

run_and_track() {
  local script="$1"
  local label="$2"
  if run_script "$script" "$label"; then
    ((SUITE_PASS++))
  else
    ((SUITE_FAIL++))
    echo ""
    echo "[WARN] Script '${script}' reported failures — continuing suite"
  fi
}

run_and_track "01_dashboard_access.sh"  "Section 1: Monitoring Dashboard Access (Tasks 1.1–1.3)"
run_and_track "02_notification_rule.sh" "Section 2: Notification Rule Configuration (Tasks 2.1–2.4)"
run_and_track "03_backpressure_test.sh" "Section 3: Back-Pressure Test (Tasks 3.1–3.6)"
run_and_track "04_schema_error_test.sh" "Section 4: Schema Error Test (Tasks 4.1–4.4)"
run_and_track "05_metrics_endpoint.sh"  "Section 5: Metrics Endpoint Validation (Tasks 5.1–5.4)"

echo ""
echo "============================================================"
echo "  TEST SUITE COMPLETE"
echo "  Sections passed: ${SUITE_PASS}/5"
echo "  Sections with failures: ${SUITE_FAIL}/5"
echo "============================================================"
[[ "$SUITE_FAIL" -eq 0 ]] && exit 0 || exit 1
