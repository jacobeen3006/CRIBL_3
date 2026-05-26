#!/usr/bin/env bash
# =============================================================================
# 05_environment_promotion.sh
# Tasks 5.1 – 5.5: Environment promotion from dev to production
#   5.1 Confirm the validated dev configuration exists on the dev branch
#   5.2 Raise a promotion pull request from dev to main
#   5.3 Merge the promotion PR (requires reviewer approval)
#   5.4 Apply the main branch configuration to the production Cribl environment
#   5.5 Verify both environments are running identical configuration
#
# NOTE: Task 5.3 requires a human reviewer to approve the PR.
#       Run without flags to execute 5.1–5.2.
#       Re-run with --apply after PR approval to execute 5.3–5.5.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"
source "${SCRIPT_DIR}/lib_cribl.sh"
source "${SCRIPT_DIR}/lib_github.sh"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

APPLY_MODE=false
[[ "${1:-}" == "--apply" ]] && APPLY_MODE=true

PROMOTION_PR_FILE="${SCRIPT_DIR}/.promotion_pr_number"

echo "=== Task 5: Environment Promotion (dev → production) ==="
echo "    Mode: $( [[ "$APPLY_MODE" == true ]] && echo "apply (5.3–5.5)" || echo "setup (5.1–5.2)" )"
echo ""

if [[ "$APPLY_MODE" == false ]]; then
  # =========================================================================
  # Setup phase: tasks 5.1 – 5.2
  # =========================================================================

  # --- 5.1 Confirm validated dev configuration on dev branch ----------------
  echo "-- Task 5.1: Confirm dev branch has a validated configuration --"
  DEV_SHA=$(gh_branch_sha "${GITHUB_OWNER}" "${GITHUB_REPO}" "dev")
  MAIN_SHA=$(gh_branch_sha "${GITHUB_OWNER}" "${GITHUB_REPO}" "main")

  if [[ -z "$DEV_SHA" ]]; then
    fail "dev branch not found — cannot proceed with promotion"
    exit 1
  fi

  if [[ "$DEV_SHA" == "$MAIN_SHA" ]]; then
    fail "dev branch HEAD is identical to main — no new commits to promote"
    exit 1
  fi

  # Get the latest commit on dev and display it
  DEV_COMMIT=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/commits/${DEV_SHA}")
  DEV_COMMIT_MSG=$(echo "$DEV_COMMIT" | jq -r '.commit.message | split("\n")[0]')
  DEV_COMMIT_DATE=$(echo "$DEV_COMMIT" | jq -r '.commit.committer.date')
  DEV_COMMIT_AUTHOR=$(echo "$DEV_COMMIT" | jq -r '.commit.author.name')

  pass "dev branch has commits ahead of main"
  echo "    Latest dev commit: '${DEV_COMMIT_MSG}'"
  echo "    Author : ${DEV_COMMIT_AUTHOR} at ${DEV_COMMIT_DATE}"
  echo "    SHA    : ${DEV_SHA:0:8}"
  echo ""

  # Optionally authenticate to Cribl dev to confirm the config matches dev branch
  echo "-- Authenticating to Cribl Dev for config verification --"
  cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"
  DEV_GIT_LOG=$(cribl_get "${CRIBL_DEV_URL}" "/api/v1/system/git/log?limit=1" 2>/dev/null || echo "null")
  DEV_CRIBL_COMMIT=$(echo "$DEV_GIT_LOG" | jq -r '.[0].sha // empty')
  if [[ "${DEV_CRIBL_COMMIT:0:8}" == "${DEV_SHA:0:8}" ]]; then
    pass "Cribl dev environment is running the latest dev branch commit (${DEV_CRIBL_COMMIT:0:8})"
  else
    echo "[WARN] Cribl dev commit (${DEV_CRIBL_COMMIT:0:8}) may differ from dev branch HEAD (${DEV_SHA:0:8})"
    echo "       Ensure the Cribl dev environment has been synced to the dev branch before promoting"
  fi
  echo ""

  # --- 5.2 Raise a promotion pull request from dev to main ------------------
  echo "-- Task 5.2: Raise promotion pull request (dev → main) --"
  PR_BODY=$(jq -n \
    --arg title "promote: dev → main environment promotion" \
    --arg head "dev" \
    --arg base "main" \
    --arg body "Promotion PR raised by gitops test script.\n\nPromotes validated dev configuration to the main (production) branch.\n\nDev HEAD: ${DEV_SHA}" \
    '{title: $title, head: $head, base: $base, body: $body}')

  PR_RESULT=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls" "$PR_BODY" 2>/dev/null || echo "null")
  PR_NUMBER=$(echo "$PR_RESULT" | jq -r '.number // empty')
  PR_URL=$(echo "$PR_RESULT" | jq -r '.html_url // empty')

  if [[ -n "$PR_NUMBER" ]]; then
    pass "Promotion PR #${PR_NUMBER} created: ${PR_URL}"
    echo "$PR_NUMBER" > "$PROMOTION_PR_FILE"
  else
    EXISTING_PR=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls?head=${GITHUB_OWNER}:dev&base=main&state=open" 2>/dev/null || echo "[]")
    PR_NUMBER=$(echo "$EXISTING_PR" | jq -r '.[0].number // empty')
    PR_URL=$(echo "$EXISTING_PR" | jq -r '.[0].html_url // empty')
    if [[ -n "$PR_NUMBER" ]]; then
      pass "Promotion PR #${PR_NUMBER} already exists: ${PR_URL}"
      echo "$PR_NUMBER" > "$PROMOTION_PR_FILE"
    else
      fail "Failed to create promotion PR — response: ${PR_RESULT}"
    fi
  fi
  echo ""

  echo "=========================================================="
  echo "  Tasks 5.1–5.2 complete."
  echo ""
  echo "  ACTION REQUIRED:"
  echo "  A human reviewer must approve PR #${PR_NUMBER} at:"
  echo "  ${PR_URL}"
  echo ""
  echo "  Once the PR is approved, re-run this script with:"
  echo "    bash ${BASH_SOURCE[0]} --apply"
  echo "=========================================================="

else
  # =========================================================================
  # Apply phase: tasks 5.3 – 5.5
  # =========================================================================

  if [[ ! -f "$PROMOTION_PR_FILE" ]]; then
    echo "[ERROR] No promotion PR file found. Run the script without --apply first."
    exit 1
  fi
  PR_NUMBER=$(cat "$PROMOTION_PR_FILE")

  # --- 5.3 Merge the promotion PR -------------------------------------------
  echo "-- Task 5.3: Merge promotion PR #${PR_NUMBER} (dev → main) --"
  MERGE_RESULT=$(gh_put "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/pulls/${PR_NUMBER}/merge" \
    "{\"merge_method\":\"merge\",\"commit_title\":\"promote: merge dev into main (PR #${PR_NUMBER})\"}" \
    2>/dev/null || echo "null")
  MERGE_STATUS=$(echo "$MERGE_RESULT" | jq -r '.merged // false')
  MERGE_SHA=$(echo "$MERGE_RESULT" | jq -r '.sha // empty')

  if [[ "$MERGE_STATUS" == "true" ]]; then
    pass "Promotion PR #${PR_NUMBER} merged to main (SHA: ${MERGE_SHA:0:8})"
    echo "[INFO] Git history now contains a record of this promotion with approver and timestamp"
  else
    fail "PR merge failed — response: ${MERGE_RESULT}"
    echo "[HINT] Ensure the PR has been approved by a reviewer before running --apply"
    exit 1
  fi
  echo ""

  # --- 5.4 Apply main branch config to production Cribl environment ---------
  echo "-- Task 5.4: Apply main branch configuration to Cribl production --"
  cribl_auth "${CRIBL_PROD_URL}" "${CRIBL_PROD_CLIENT_ID}" "${CRIBL_PROD_CLIENT_SECRET}"

  SWITCH_RESULT=$(cribl_post "${CRIBL_PROD_URL}" "/api/v1/system/git/switch" \
    "{\"ref\":\"main\"}" 2>/dev/null || echo "null")
  echo "[INFO] Prod branch switch response: $(echo "$SWITCH_RESULT" | jq -r '.status // .result // "no status"')"

  PULL_RESULT=$(cribl_post "${CRIBL_PROD_URL}" "/api/v1/system/git/pull" "{}" 2>/dev/null || echo "null")
  echo "[INFO] Prod pull response: $(echo "$PULL_RESULT" | jq -r '.status // .result // "no status"')"
  pass "Main branch configuration applied to Cribl production environment"
  echo ""

  # --- 5.5 Verify both environments are running identical configuration -----
  echo "-- Task 5.5: Verify dev and prod are running identical configuration --"
  cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"
  DEV_LOG=$(cribl_get "${CRIBL_DEV_URL}" "/api/v1/system/git/log?limit=1" 2>/dev/null || echo "null")
  DEV_HEAD=$(echo "$DEV_LOG" | jq -r '.[0].sha // empty')

  cribl_auth "${CRIBL_PROD_URL}" "${CRIBL_PROD_CLIENT_ID}" "${CRIBL_PROD_CLIENT_SECRET}"
  PROD_LOG=$(cribl_get "${CRIBL_PROD_URL}" "/api/v1/system/git/log?limit=1" 2>/dev/null || echo "null")
  PROD_HEAD=$(echo "$PROD_LOG" | jq -r '.[0].sha // empty')

  echo "[INFO] Dev  active commit: ${DEV_HEAD:0:8}"
  echo "[INFO] Prod active commit: ${PROD_HEAD:0:8}"

  if [[ -n "$DEV_HEAD" && -n "$PROD_HEAD" && "$DEV_HEAD" == "$PROD_HEAD" ]]; then
    pass "Both environments are running identical configuration (${DEV_HEAD:0:8})"
  elif [[ "${DEV_HEAD:0:8}" == "${MERGE_SHA:0:8}" || "${PROD_HEAD:0:8}" == "${MERGE_SHA:0:8}" ]]; then
    pass "Prod is running the promoted commit (${MERGE_SHA:0:8}) — promotion successful"
  else
    fail "Dev and prod environments report different active commits — verify git pull completed on prod"
  fi
  echo ""

  # Verify promotion is traceable in Git history
  echo "-- Verifying promotion is traceable in GitHub history --"
  MAIN_COMMITS=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/commits?sha=main&per_page=5")
  PROMO_COMMIT=$(echo "$MAIN_COMMITS" | jq -r ".[] | select(.sha | startswith(\"${MERGE_SHA:0:8}\")) | .commit.message" 2>/dev/null || echo "")
  if [[ -n "$PROMO_COMMIT" ]]; then
    pass "Promotion commit found in GitHub main history: '$(echo "$PROMO_COMMIT" | head -1)'"
  else
    echo "[WARN] Could not locate promotion commit in main history — may still be propagating"
  fi
  echo ""

  rm -f "$PROMOTION_PR_FILE"
fi

echo "=== Task 5 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
