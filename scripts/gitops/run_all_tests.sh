#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh
# Master script — runs all GitOps testing scripts in sequence.
# Human-review steps (PR approvals) are flagged with PAUSE markers.
# Run with --dry-run to validate prerequisites without making any changes.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

# --- Colour helpers (disabled if no TTY) --------------------------------------
if [[ -t 1 ]]; then
  RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
else
  RED=''; GREEN=''; YELLOW=''; NC=''
fi

header() { echo -e "${YELLOW}>>>>>> $1 <<<<<<${NC}"; echo ""; }
ok()     { echo -e "${GREEN}[OK]${NC} $1"; }
err()    { echo -e "${RED}[ERROR]${NC} $1"; }

# --- Verify config.env exists --------------------------------------------------
if [[ ! -f "${SCRIPT_DIR}/config.env" ]]; then
  err "config.env not found in ${SCRIPT_DIR}"
  echo "    Copy config.env.example to config.env and fill in all values."
  echo "    cp ${SCRIPT_DIR}/config.env.example ${SCRIPT_DIR}/config.env"
  exit 1
fi

# Make all scripts executable
chmod +x "${SCRIPT_DIR}"/*.sh 2>/dev/null || true

OVERALL_PASS=0
OVERALL_FAIL=0

run_step() {
  local step_name="$1"
  local script="$2"
  shift 2
  local args=("$@")

  header "${step_name}"
  if [[ "$DRY_RUN" == true ]]; then
    echo "[DRY RUN] Would execute: bash ${script} ${args[*]:-}"
    ((OVERALL_PASS++))
    return 0
  fi

  if bash "${script}" "${args[@]:-}"; then
    ok "${step_name} completed successfully"
    ((OVERALL_PASS++))
  else
    err "${step_name} reported failures — see output above"
    ((OVERALL_FAIL++))
    return 1
  fi
  echo ""
}

pause_for_review() {
  local message="$1"
  echo ""
  echo -e "${YELLOW}========================================${NC}"
  echo -e "${YELLOW}  MANUAL STEP REQUIRED${NC}"
  echo -e "${YELLOW}========================================${NC}"
  echo "$message"
  echo ""
  if [[ -t 0 ]]; then
    read -rp "Press ENTER once the manual step is complete, or Ctrl+C to abort... " _
  else
    echo "[INFO] Non-interactive mode — skipping pause. Ensure the manual step is complete."
    echo "       Re-run the master script after completing all manual PR approvals."
    exit 0
  fi
  echo ""
}

echo ""
echo "========================================================"
echo "  Cribl GitOps Configuration Management — Test Suite"
echo "  $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "  $( [[ "$DRY_RUN" == true ]] && echo "MODE: DRY RUN" || echo "MODE: LIVE" )"
echo "========================================================"
echo ""

# --- Preflight ----------------------------------------------------------------
run_step "Step 0: Preflight Checks" \
  "${SCRIPT_DIR}/00_preflight_check.sh"

# --- Task 1 -------------------------------------------------------------------
run_step "Step 1: GitHub Repository Setup (Tasks 1.1–1.4)" \
  "${SCRIPT_DIR}/01_github_repo_setup.sh"

# --- Task 2 -------------------------------------------------------------------
run_step "Step 2: Cribl Git Integration Configuration (Tasks 2.1–2.3)" \
  "${SCRIPT_DIR}/02_cribl_git_config.sh"

# --- Task 3 -------------------------------------------------------------------
run_step "Step 3: Initial Configuration Export (Tasks 3.1–3.2)" \
  "${SCRIPT_DIR}/03_initial_config_export.sh"

# --- Task 4 (setup) -----------------------------------------------------------
run_step "Step 4a: GitOps Change Workflow — Setup (Tasks 4.1–4.4)" \
  "${SCRIPT_DIR}/04_gitops_change_workflow.sh"

pause_for_review \
  "  A pull request has been opened for the GitOps change workflow.
  Please approve the PR in GitHub as described in the output above,
  then press ENTER to continue with the merge and verification steps."

# --- Task 4 (merge) -----------------------------------------------------------
run_step "Step 4b: GitOps Change Workflow — Merge and Verify (Tasks 4.5–4.6)" \
  "${SCRIPT_DIR}/04_gitops_change_workflow.sh" "--merge"

# --- Task 5 (setup) -----------------------------------------------------------
run_step "Step 5a: Environment Promotion — Setup (Tasks 5.1–5.2)" \
  "${SCRIPT_DIR}/05_environment_promotion.sh"

pause_for_review \
  "  A promotion pull request (dev → main) has been opened.
  Please approve the PR in GitHub as described in the output above,
  then press ENTER to continue with the promotion apply steps."

# --- Task 5 (apply) -----------------------------------------------------------
run_step "Step 5b: Environment Promotion — Apply (Tasks 5.3–5.5)" \
  "${SCRIPT_DIR}/05_environment_promotion.sh" "--apply"

# --- Task 6 -------------------------------------------------------------------
run_step "Step 6: Rollback Demonstration (Tasks 6.1–6.4)" \
  "${SCRIPT_DIR}/06_rollback_demo.sh"

# --- Final summary ------------------------------------------------------------
echo ""
echo "========================================================"
echo "  Final Test Summary"
echo "  Steps passed : ${OVERALL_PASS}"
echo "  Steps failed : ${OVERALL_FAIL}"
echo "========================================================"
echo ""
if [[ "$OVERALL_FAIL" -gt 0 ]]; then
  err "One or more steps failed. Review the output above."
  exit 1
else
  ok "All test steps completed successfully."
  exit 0
fi
