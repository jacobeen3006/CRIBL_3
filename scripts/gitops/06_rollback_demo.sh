#!/usr/bin/env bash
# =============================================================================
# 06_rollback_demo.sh
# Tasks 6.1 – 6.4: Configuration rollback demonstration
#   6.1 Identify the previous known-good commit SHA in main branch history
#   6.2 Apply the previous commit's configuration to the Cribl environment
#   6.3 Verify the Cribl environment has reverted to the previous configuration
#   6.4 Confirm the rollback is recorded in the Git history
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"
source "${SCRIPT_DIR}/lib_cribl.sh"
source "${SCRIPT_DIR}/lib_github.sh"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 6: Rollback Demonstration ==="
echo ""

# --- Authenticate to Cribl Dev ------------------------------------------------
echo "-- Authenticating to Cribl Dev --"
cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"
echo ""

# --- 6.1 Identify the previous known-good commit in main ----------------------
echo "-- Task 6.1: Identify previous known-good commit in main --"
COMMITS=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/commits?sha=main&per_page=5")
COMMIT_COUNT=$(echo "$COMMITS" | jq 'length')

if [[ "$COMMIT_COUNT" -lt 2 ]]; then
  fail "Main branch has fewer than 2 commits — cannot demonstrate rollback (need at least 2 commits)"
  echo "[HINT] Run 03_initial_config_export.sh and 04_gitops_change_workflow.sh first to create commits"
  exit 1
fi

CURRENT_SHA=$(echo "$COMMITS" | jq -r '.[0].sha')
CURRENT_MSG=$(echo "$COMMITS" | jq -r '.[0].commit.message | split("\n")[0]')
PREVIOUS_SHA=$(echo "$COMMITS" | jq -r '.[1].sha')
PREVIOUS_MSG=$(echo "$COMMITS" | jq -r '.[1].commit.message | split("\n")[0]')
PREVIOUS_DATE=$(echo "$COMMITS" | jq -r '.[1].commit.committer.date')

pass "Previous known-good commit identified"
echo "    Current  (HEAD):   ${CURRENT_SHA:0:8} — '${CURRENT_MSG}'"
echo "    Rollback target:   ${PREVIOUS_SHA:0:8} — '${PREVIOUS_MSG}'"
echo "    Target date:       ${PREVIOUS_DATE}"
echo ""

# Read the current pipeline state as a baseline for verification
PIPELINE_BEFORE=$(cribl_get "${CRIBL_DEV_URL}" \
  "/api/v1/m/${CRIBL_DEV_GROUP}/pipelines/${TEST_PIPELINE_ID}" 2>/dev/null || echo "null")
DESCRIPTION_BEFORE=$(echo "$PIPELINE_BEFORE" | jq -r '.description // empty')
echo "[INFO] Pipeline '${TEST_PIPELINE_ID}' current description: '${DESCRIPTION_BEFORE}'"
echo ""

# --- 6.2 Apply the previous commit's configuration to Cribl ------------------
echo "-- Task 6.2: Apply previous commit config to Cribl (switch to ${PREVIOUS_SHA:0:8}) --"

# Switch Cribl to the previous commit SHA
SWITCH_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/switch" \
  "{\"ref\":\"${PREVIOUS_SHA}\"}" 2>/dev/null || echo "null")
SWITCH_STATUS=$(echo "$SWITCH_RESULT" | jq -r '.status // .result // .ok // empty')
echo "[INFO] Switch response: $(echo "$SWITCH_RESULT" | jq -r '.status // .result // "no status"')"

if [[ "$SWITCH_STATUS" == "ok" || "$SWITCH_STATUS" == "success" || "$SWITCH_STATUS" == "true" ]]; then
  pass "Cribl switched to previous commit ${PREVIOUS_SHA:0:8}"
else
  echo "[WARN] Switch response was not explicit success — proceeding to verification step"
fi
echo ""

# --- 6.3 Verify the Cribl environment has reverted ---------------------------
echo "-- Task 6.3: Verify Cribl environment is running the previous configuration --"

# Verify via Cribl git log that the active commit matches the rollback target
sleep 2  # allow Cribl to apply config
cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"

GIT_LOG=$(cribl_get "${CRIBL_DEV_URL}" "/api/v1/system/git/log?limit=1" 2>/dev/null || echo "null")
ACTIVE_COMMIT=$(echo "$GIT_LOG" | jq -r '.[0].sha // empty')

if [[ "${ACTIVE_COMMIT}" == "${PREVIOUS_SHA}" || "${ACTIVE_COMMIT:0:8}" == "${PREVIOUS_SHA:0:8}" ]]; then
  pass "Cribl environment is running commit ${PREVIOUS_SHA:0:8} — rollback verified via git log"
else
  echo "[WARN] Active commit from Cribl git log: '${ACTIVE_COMMIT}' — expected: '${PREVIOUS_SHA:0:8}'"
  echo "       Falling back to pipeline config comparison"

  PIPELINE_AFTER=$(cribl_get "${CRIBL_DEV_URL}" \
    "/api/v1/m/${CRIBL_DEV_GROUP}/pipelines/${TEST_PIPELINE_ID}" 2>/dev/null || echo "null")
  DESCRIPTION_AFTER=$(echo "$PIPELINE_AFTER" | jq -r '.description // empty')

  if [[ "$DESCRIPTION_AFTER" != "$DESCRIPTION_BEFORE" ]]; then
    pass "Pipeline configuration changed after rollback — environment reflects previous config"
    echo "    Before rollback: '${DESCRIPTION_BEFORE}'"
    echo "    After rollback:  '${DESCRIPTION_AFTER}'"
  else
    fail "Pipeline description unchanged after rollback — rollback may not have applied"
  fi
fi
echo ""

# --- 6.4 Record rollback in Git history as a revert commit -------------------
echo "-- Task 6.4: Record rollback in Git history --"

# Create a revert commit: merge the previous SHA as a new commit on main
# Use GitHub API to create a revert commit via a branch
REVERT_BRANCH="revert/rollback-to-${PREVIOUS_SHA:0:8}"
MAIN_SHA=$(gh_branch_sha "${GITHUB_OWNER}" "${GITHUB_REPO}" "main")

# Create a temporary revert branch pointing to the previous commit
REVERT_REF=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/refs" \
  "{\"ref\":\"refs/heads/${REVERT_BRANCH}\",\"sha\":\"${PREVIOUS_SHA}\"}" 2>/dev/null || echo "null")

if [[ "$(echo "$REVERT_REF" | jq -r '.ref // empty')" ]]; then
  # Merge the revert branch back to main to record the rollback event
  MERGE_BODY=$(jq -n \
    --arg base "main" \
    --arg head "$REVERT_BRANCH" \
    --arg msg "revert: rollback to ${PREVIOUS_SHA:0:8} ('${PREVIOUS_MSG}')" \
    '{base: $base, head: $head, commit_message: $msg}')

  MERGE_RESULT=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/merges" "$MERGE_BODY" 2>/dev/null || echo "null")
  MERGE_SHA=$(echo "$MERGE_RESULT" | jq -r '.sha // empty')

  if [[ -n "$MERGE_SHA" ]]; then
    pass "Rollback recorded in main history — revert merge commit: ${MERGE_SHA:0:8}"
    # Clean up the temporary revert branch
    curl -sf -X DELETE \
      -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/refs/heads/${REVERT_BRANCH}" \
      &>/dev/null || true
    echo "[INFO] Temporary revert branch '${REVERT_BRANCH}' removed"
  else
    echo "[WARN] Merge result: ${MERGE_RESULT}"
    fail "Could not record revert commit in main history"
  fi
else
  # Fallback: create a direct tag to mark the rollback
  TAG_SHA=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/refs" \
    "{\"ref\":\"refs/tags/rollback-$(date +%Y%m%d%H%M)\",\"sha\":\"${PREVIOUS_SHA}\"}" \
    2>/dev/null | jq -r '.ref // empty')
  if [[ -n "$TAG_SHA" ]]; then
    pass "Rollback recorded as a tag in Git history pointing to ${PREVIOUS_SHA:0:8}"
  else
    fail "Could not record rollback in Git history — manual git revert and push required"
  fi
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 6 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
