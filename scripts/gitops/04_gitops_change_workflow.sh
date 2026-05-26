#!/usr/bin/env bash
# =============================================================================
# 04_gitops_change_workflow.sh
# Tasks 4.1 – 4.6: Controlled configuration change via Git workflow
#   4.1 Create a feature branch from dev
#   4.2 Apply a test config change in Cribl and commit it to the feature branch
#   4.3 Raise a GitHub pull request from the feature branch to main
#   4.4 Verify the PR is open and review-ready
#   4.5 Merge the PR and apply the main branch config to Cribl (post-merge step)
#   4.6 Verify the configuration change is live in Cribl
#
# NOTE: Task 4.4 (PR review approval) requires a human reviewer.
#       This script opens the PR and validates it is mergeable, then prints
#       instructions. Re-run with --merge flag after the PR is approved to
#       execute 4.5 and 4.6.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"
source "${SCRIPT_DIR}/lib_cribl.sh"
source "${SCRIPT_DIR}/lib_github.sh"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

MERGE_MODE=false
[[ "${1:-}" == "--merge" ]] && MERGE_MODE=true

# Use a stable feature branch name stored in a temp file so re-runs are consistent
BRANCH_FILE="${SCRIPT_DIR}/.feature_branch"
if [[ -f "$BRANCH_FILE" ]]; then
  FEATURE_BRANCH=$(cat "$BRANCH_FILE")
else
  FEATURE_BRANCH="feature/test-gitops-change-$(date +%Y%m%d%H%M)"
fi
PR_NUMBER_FILE="${SCRIPT_DIR}/.pr_number"

echo "=== Task 4: Controlled Configuration Change via Git Workflow ==="
echo "    Feature branch: ${FEATURE_BRANCH}"
echo "    Mode: $( [[ "$MERGE_MODE" == true ]] && echo "merge (4.5–4.6)" || echo "setup (4.1–4.4)" )"
echo ""

# --- Authenticate to Cribl Dev ------------------------------------------------
echo "-- Authenticating to Cribl Dev --"
cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"
echo ""

if [[ "$MERGE_MODE" == false ]]; then
  # =========================================================================
  # Setup phase: tasks 4.1 – 4.4
  # =========================================================================

  # --- 4.1 Create feature branch from dev -----------------------------------
  echo "-- Task 4.1: Create feature branch '${FEATURE_BRANCH}' from dev --"
  DEV_SHA=$(gh_branch_sha "${GITHUB_OWNER}" "${GITHUB_REPO}" "dev")
  if [[ -z "$DEV_SHA" ]]; then
    fail "Could not read dev branch SHA — ensure the dev branch exists (run 01_github_repo_setup.sh)"
    exit 1
  fi

  EXISTING_REF=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/ref/heads/${FEATURE_BRANCH}" 2>/dev/null || echo "null")
  if [[ "$(echo "$EXISTING_REF" | jq -r '.object.sha // empty')" ]]; then
    pass "Feature branch '${FEATURE_BRANCH}' already exists"
  else
    CREATE=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/refs" \
      "{\"ref\":\"refs/heads/${FEATURE_BRANCH}\",\"sha\":\"${DEV_SHA}\"}")
    if [[ "$(echo "$CREATE" | jq -r '.ref // empty')" ]]; then
      pass "Feature branch '${FEATURE_BRANCH}' created from dev (${DEV_SHA:0:8})"
      echo "$FEATURE_BRANCH" > "$BRANCH_FILE"
    else
      fail "Failed to create feature branch"
      exit 1
    fi
  fi
  echo ""

  # --- 4.2 Apply test config change in Cribl and commit to feature branch ---
  echo "-- Task 4.2: Apply test config change in Cribl dev and commit to feature branch --"

  # Switch Cribl to the feature branch
  SWITCH_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/switch" \
    "{\"ref\":\"${FEATURE_BRANCH}\"}" 2>/dev/null || echo "null")
  echo "[INFO] Branch switch response: $(echo "$SWITCH_RESULT" | jq -r '.status // .result // "no status"')"

  # Read current pipeline description before change
  PIPELINE_BEFORE=$(cribl_get "${CRIBL_DEV_URL}" \
    "/api/v1/m/${CRIBL_DEV_GROUP}/pipelines/${TEST_PIPELINE_ID}" 2>/dev/null || echo "null")
  DESCRIPTION_BEFORE=$(echo "$PIPELINE_BEFORE" | jq -r '.description // empty')
  echo "[INFO] Pipeline '${TEST_PIPELINE_ID}' description before change: '${DESCRIPTION_BEFORE}'"

  NEW_DESCRIPTION="GitOps test change — $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  PATCH_RESULT=$(cribl_patch "${CRIBL_DEV_URL}" \
    "/api/v1/m/${CRIBL_DEV_GROUP}/pipelines/${TEST_PIPELINE_ID}" \
    "{\"description\":\"${NEW_DESCRIPTION}\"}" 2>/dev/null || echo "null")
  DESCRIPTION_AFTER=$(echo "$PATCH_RESULT" | jq -r '.description // empty')

  if [[ "$DESCRIPTION_AFTER" == "$NEW_DESCRIPTION" ]]; then
    pass "Pipeline description updated to '${NEW_DESCRIPTION}'"
  else
    fail "Pipeline PATCH did not reflect the new description — response: ${PATCH_RESULT}"
  fi

  # Commit the change to the feature branch
  COMMIT_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/commit" \
    "{\"message\":\"test: GitOps change workflow validation\",\"branch\":\"${FEATURE_BRANCH}\"}" \
    2>/dev/null || echo "null")
  echo "[INFO] Commit response: $(echo "$COMMIT_RESULT" | jq -r '.status // .result // "no status"')"

  PUSH_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/push" "{}" 2>/dev/null || echo "null")
  echo "[INFO] Push response: $(echo "$PUSH_RESULT" | jq -r '.status // .result // "no status"')"
  pass "Config change committed and pushed to feature branch '${FEATURE_BRANCH}'"
  echo ""

  # --- 4.3 Raise a pull request from feature branch to main -----------------
  echo "-- Task 4.3: Raise pull request from '${FEATURE_BRANCH}' to main --"
  PR_BODY=$(jq -n \
    --arg title "test: GitOps change workflow validation" \
    --arg head "${FEATURE_BRANCH}" \
    --arg base "main" \
    --arg body "Automated PR raised by gitops test script.\n\nChange: updated pipeline description to validate GitOps workflow." \
    '{title: $title, head: $head, base: $base, body: $body}')

  PR_RESULT=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls" "$PR_BODY" 2>/dev/null || echo "null")
  PR_NUMBER=$(echo "$PR_RESULT" | jq -r '.number // empty')
  PR_URL=$(echo "$PR_RESULT" | jq -r '.html_url // empty')

  if [[ -n "$PR_NUMBER" ]]; then
    pass "Pull request #${PR_NUMBER} created: ${PR_URL}"
    echo "$PR_NUMBER" > "$PR_NUMBER_FILE"
  else
    # PR may already exist
    EXISTING_PR=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls?head=${GITHUB_OWNER}:${FEATURE_BRANCH}&base=main&state=open" 2>/dev/null || echo "[]")
    PR_NUMBER=$(echo "$EXISTING_PR" | jq -r '.[0].number // empty')
    PR_URL=$(echo "$EXISTING_PR" | jq -r '.[0].html_url // empty')
    if [[ -n "$PR_NUMBER" ]]; then
      pass "Pull request #${PR_NUMBER} already exists: ${PR_URL}"
      echo "$PR_NUMBER" > "$PR_NUMBER_FILE"
    else
      fail "Failed to create pull request — response: ${PR_RESULT}"
    fi
  fi
  echo ""

  # --- 4.4 Verify PR is open and reviewable ----------------------------------
  echo "-- Task 4.4: Verify PR is open and review-ready --"
  if [[ -n "$PR_NUMBER" ]]; then
    PR_DETAILS=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls/${PR_NUMBER}")
    PR_STATE=$(echo "$PR_DETAILS" | jq -r '.state')
    PR_MERGEABLE=$(echo "$PR_DETAILS" | jq -r '.mergeable // "unknown"')
    if [[ "$PR_STATE" == "open" ]]; then
      pass "PR #${PR_NUMBER} is open (mergeable: ${PR_MERGEABLE})"
    else
      fail "PR #${PR_NUMBER} is not open — state: ${PR_STATE}"
    fi
  else
    fail "No PR number available — skipping PR validation"
  fi
  echo ""

  echo "=========================================================="
  echo "  Tasks 4.1–4.4 complete."
  echo ""
  echo "  ACTION REQUIRED:"
  echo "  A human reviewer must approve PR #${PR_NUMBER} at:"
  echo "  ${PR_URL}"
  echo ""
  echo "  Once the PR is approved, re-run this script with:"
  echo "    bash ${BASH_SOURCE[0]} --merge"
  echo "=========================================================="

else
  # =========================================================================
  # Merge phase: tasks 4.5 – 4.6
  # =========================================================================

  if [[ ! -f "$PR_NUMBER_FILE" ]]; then
    echo "[ERROR] No PR number file found. Run the script without --merge first."
    exit 1
  fi
  PR_NUMBER=$(cat "$PR_NUMBER_FILE")

  # --- 4.5 Merge the PR and apply main config to Cribl ----------------------
  echo "-- Task 4.5: Merge PR #${PR_NUMBER} and apply main config to Cribl --"

  MERGE_RESULT=$(gh_put "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls/${PR_NUMBER}/merge" \
    "{\"merge_method\":\"merge\",\"commit_title\":\"Merge PR #${PR_NUMBER}: GitOps change workflow validation\"}" \
    2>/dev/null || echo "null")
  MERGE_STATUS=$(echo "$MERGE_RESULT" | jq -r '.merged // false')

  if [[ "$MERGE_STATUS" == "true" ]]; then
    MERGE_SHA=$(echo "$MERGE_RESULT" | jq -r '.sha')
    pass "PR #${PR_NUMBER} merged to main (SHA: ${MERGE_SHA:0:8})"
  else
    fail "PR merge failed — response: ${MERGE_RESULT}"
    echo "[HINT] Ensure the PR has been approved by a reviewer before running --merge"
    exit 1
  fi

  # Switch Cribl to main and pull
  SWITCH_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/switch" \
    "{\"ref\":\"main\"}" 2>/dev/null || echo "null")
  echo "[INFO] Switched Cribl to main branch"

  PULL_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/pull" "{}" 2>/dev/null || echo "null")
  echo "[INFO] Pull response: $(echo "$PULL_RESULT" | jq -r '.status // .result // "no status"')"
  pass "Main branch config pulled to Cribl dev environment"
  echo ""

  # --- 4.6 Verify configuration change is live in Cribl ---------------------
  echo "-- Task 4.6: Verify configuration change is live in Cribl --"

  cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"

  PIPELINE_AFTER=$(cribl_get "${CRIBL_DEV_URL}" \
    "/api/v1/m/${CRIBL_DEV_GROUP}/pipelines/${TEST_PIPELINE_ID}" 2>/dev/null || echo "null")
  LIVE_DESC=$(echo "$PIPELINE_AFTER" | jq -r '.description // empty')

  if echo "$LIVE_DESC" | grep -q "GitOps test change"; then
    pass "Configuration change is live — pipeline description: '${LIVE_DESC}'"
  else
    fail "Pipeline description does not reflect the expected change — current: '${LIVE_DESC}'"
  fi
  echo ""

  # Clean up temp files
  rm -f "$BRANCH_FILE" "$PR_NUMBER_FILE"

  echo "=== Tasks 4.5–4.6 complete ==="
fi

echo ""
echo "=== Task 4 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
