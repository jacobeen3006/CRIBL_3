#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh
# Master script — runs all Cribl API management test scripts in sequence.
# Run with --dry-run to validate prerequisites without making any changes.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

if [[ -t 1 ]]; then
  GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
else
  GREEN=''; YELLOW=''; RED=''; NC=''
fi

header() { echo -e "${YELLOW}>>>>>> $1 <<<<<<${NC}"; echo ""; }
ok()     { echo -e "${GREEN}[OK]${NC} $1"; }
err()    { echo -e "${RED}[ERROR]${NC} $1"; }

if [[ ! -f "${SCRIPT_DIR}/config.env" ]]; then
  err "config.env not found in ${SCRIPT_DIR}"
  echo "    cp ${SCRIPT_DIR}/config.env.example ${SCRIPT_DIR}/config.env"
  echo "    Then fill in all values."
  exit 1
fi

chmod +x "${SCRIPT_DIR}"/*.sh 2>/dev/null || true

OVERALL_PASS=0; OVERALL_FAIL=0

run_step() {
  local name="$1"; local script="$2"
  header "$name"
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY RUN] Would execute: bash ${script}"; ((OVERALL_PASS++)); return 0
  fi
  if bash "$script"; then
    ok "${name} completed successfully"; ((OVERALL_PASS++))
  else
    err "${name} reported failures"; ((OVERALL_FAIL++)); return 1
  fi
  echo ""
}

echo ""
echo "========================================================"
echo "  Cribl API Management — Test Suite"
echo "  $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "  $( [[ "$DRY_RUN" == true ]] && echo "MODE: DRY RUN" || echo "MODE: LIVE" )"
echo "========================================================"
echo ""

run_step "Task 1: API Access Prerequisites"       "${SCRIPT_DIR}/01_prerequisites.sh"
run_step "Task 2: Authentication"                  "${SCRIPT_DIR}/02_authentication.sh"
run_step "Task 3: Configuration Retrieval"         "${SCRIPT_DIR}/03_config_retrieval.sh"
run_step "Task 4: Configuration Change via API"    "${SCRIPT_DIR}/04_config_change.sh"
run_step "Task 5: Change Validation and Revert"    "${SCRIPT_DIR}/05_change_validation.sh"

echo ""
echo "========================================================"
echo "  Final Summary"
echo "  Steps passed : ${OVERALL_PASS}"
echo "  Steps failed : ${OVERALL_FAIL}"
echo "========================================================"
echo ""
if [[ "$OVERALL_FAIL" -gt 0 ]]; then
  err "One or more steps failed. Review output above."; exit 1
else
  ok "All test steps completed successfully."; exit 0
fi
