#!/usr/bin/env bash
# =============================================================================
# 01_github_repo_setup.sh
# Tasks 1.1 – 1.4: GitHub repository setup
#   1.1 Verify the designated repository and config directory exist
#   1.2 Verify (or create) the main and dev branches
#   1.3 Verify the GitHub PAT has the required scopes
#   1.4 Verify (or apply) branch protection on main
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"
source "${SCRIPT_DIR}/lib_github.sh"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 1: GitHub Repository Setup ==="
echo ""

# --- 1.1 Repository and config directory exist --------------------------------
echo "-- Task 1.1: Repository and config directory --"

REPO_INFO=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}" 2>/dev/null || echo "null")
if [[ "$(echo "$REPO_INFO" | jq -r '.id // empty')" ]]; then
  pass "Repository ${GITHUB_OWNER}/${GITHUB_REPO} exists"
else
  fail "Repository ${GITHUB_OWNER}/${GITHUB_REPO} not found — create it before running this script"
fi

# Check if the config directory exists by listing its contents
TREE_RESPONSE=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/contents/${GITHUB_CONFIG_PATH}" 2>/dev/null || echo "null")
if [[ "$(echo "$TREE_RESPONSE" | jq -r 'if type=="array" then "ok" elif .type=="dir" then "ok" else empty end' 2>/dev/null)" == "ok" ]]; then
  pass "Config directory '${GITHUB_CONFIG_PATH}' exists in repository"
else
  echo "[INFO] Config directory '${GITHUB_CONFIG_PATH}' does not yet exist — it will be created on first Cribl export"
fi
echo ""

# --- 1.2 main and dev branches exist -----------------------------------------
echo "-- Task 1.2: Branch existence --"
for branch in main dev; do
  REF=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/ref/heads/${branch}" 2>/dev/null || echo "null")
  SHA=$(echo "$REF" | jq -r '.object.sha // empty')
  if [[ -n "$SHA" ]]; then
    pass "Branch '${branch}' exists (HEAD: ${SHA:0:8})"
  else
    echo "[INFO] Branch '${branch}' does not exist — creating from default branch"
    DEFAULT_BRANCH=$(echo "$REPO_INFO" | jq -r '.default_branch // "main"')
    DEFAULT_SHA=$(gh_branch_sha "${GITHUB_OWNER}" "${GITHUB_REPO}" "${DEFAULT_BRANCH}")
    CREATE_RESULT=$(gh_post "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/refs" \
      "{\"ref\":\"refs/heads/${branch}\",\"sha\":\"${DEFAULT_SHA}\"}" 2>/dev/null || echo "null")
    if [[ "$(echo "$CREATE_RESULT" | jq -r '.ref // empty')" ]]; then
      pass "Branch '${branch}' created from ${DEFAULT_BRANCH} (${DEFAULT_SHA:0:8})"
    else
      fail "Failed to create branch '${branch}'"
    fi
  fi
done
echo ""

# --- 1.3 PAT scope verification -----------------------------------------------
echo "-- Task 1.3: GitHub PAT scope verification --"
# GitHub returns scopes in the X-OAuth-Scopes header
SCOPE_HEADER=$(curl -sI \
  -H "Authorization: Bearer ${GITHUB_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/user" | grep -i "x-oauth-scopes" || echo "")

if echo "$SCOPE_HEADER" | grep -qi "repo"; then
  pass "GitHub PAT has 'repo' scope — read and write access confirmed"
else
  # Fine-grained PATs don't return X-OAuth-Scopes; verify via a write test
  TEST_WRITE=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}" 2>/dev/null || echo "null")
  PERMISSIONS=$(echo "$TEST_WRITE" | jq -r '.permissions.push // empty')
  if [[ "$PERMISSIONS" == "true" ]]; then
    pass "GitHub PAT has push permission on the repository (fine-grained token)"
  else
    fail "Could not confirm repository write permission — verify PAT scopes include 'repo' (classic) or 'Contents: Read and write' (fine-grained)"
  fi
fi
echo ""

# --- 1.4 Branch protection on main -------------------------------------------
echo "-- Task 1.4: Branch protection on main --"
PROTECTION=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/branches/main/protection" 2>/dev/null || echo "null")
REQUIRED_REVIEWS=$(echo "$PROTECTION" | jq -r '.required_pull_request_reviews.required_approving_review_count // empty')

if [[ -n "$REQUIRED_REVIEWS" && "$REQUIRED_REVIEWS" -ge 1 ]]; then
  pass "Branch protection on 'main' requires ${REQUIRED_REVIEWS} approving review(s)"
else
  echo "[INFO] Branch protection not set on 'main' — applying minimum protection (1 reviewer required)"
  PROTECTION_BODY=$(cat <<'EOF'
{
  "required_status_checks": null,
  "enforce_admins": false,
  "required_pull_request_reviews": {
    "required_approving_review_count": 1,
    "dismiss_stale_reviews": true
  },
  "restrictions": null
}
EOF
)
  RESULT=$(gh_put "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/branches/main/protection" \
    "$PROTECTION_BODY" 2>/dev/null || echo "null")
  if [[ "$(echo "$RESULT" | jq -r '.required_pull_request_reviews.required_approving_review_count // empty')" ]]; then
    pass "Branch protection applied to 'main' (1 reviewer required)"
  else
    fail "Failed to apply branch protection on 'main' — check that the PAT has admin:repo scope or repository admin rights"
  fi
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
