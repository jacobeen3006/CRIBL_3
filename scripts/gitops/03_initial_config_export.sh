#!/usr/bin/env bash
# =============================================================================
# 03_initial_config_export.sh
# Tasks 3.1 – 3.2: Initial Cribl configuration export to GitHub
#   3.1 Trigger an initial config commit from Cribl to the main branch
#   3.2 Verify the commit appears in the GitHub repository with config files
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"
source "${SCRIPT_DIR}/lib_cribl.sh"
source "${SCRIPT_DIR}/lib_github.sh"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 3: Initial Configuration Export ==="
echo ""

# --- Authenticate to Cribl Dev ------------------------------------------------
echo "-- Authenticating to Cribl Dev --"
cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"
echo ""

# --- 3.1 Commit current config to main branch ---------------------------------
echo "-- Task 3.1: Commit current Cribl config to main branch --"

# Record the current HEAD SHA before commit so we can detect a new commit
PRE_COMMIT_SHA=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/ref/heads/main" 2>/dev/null \
  | jq -r '.object.sha // empty')
echo "[INFO] Pre-commit main HEAD: ${PRE_COMMIT_SHA:0:8}"

COMMIT_BODY=$(jq -n \
  --arg msg "chore: initial Cribl config export" \
  --arg branch "main" \
  '{message: $msg, branch: $branch}')

COMMIT_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/commit" "$COMMIT_BODY" 2>/dev/null || echo "null")
COMMIT_STATUS=$(echo "$COMMIT_RESULT" | jq -r '.status // .result // .ok // empty')

if [[ "$COMMIT_STATUS" == "ok" || "$COMMIT_STATUS" == "success" || "$COMMIT_STATUS" == "true" ]]; then
  pass "Cribl config commit triggered successfully"
else
  echo "[WARN] Commit response did not confirm success explicitly — response: ${COMMIT_RESULT}"
  echo "[INFO] Attempting to push any pending commits to remote"
fi

# Push to remote
PUSH_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/push" "{}" 2>/dev/null || echo "null")
PUSH_STATUS=$(echo "$PUSH_RESULT" | jq -r '.status // .result // .ok // empty')
if [[ "$PUSH_STATUS" == "ok" || "$PUSH_STATUS" == "success" || "$PUSH_STATUS" == "true" ]]; then
  pass "Config pushed to GitHub main branch"
else
  echo "[WARN] Push response: ${PUSH_RESULT}"
fi
echo ""

# --- 3.2 Verify commit appears in GitHub repository --------------------------
echo "-- Task 3.2: Verify commit in GitHub repository --"

# Allow a few seconds for GitHub to reflect the push
sleep 3

POST_COMMIT_SHA=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/ref/heads/main" 2>/dev/null \
  | jq -r '.object.sha // empty')

if [[ -n "$POST_COMMIT_SHA" && "$POST_COMMIT_SHA" != "$PRE_COMMIT_SHA" ]]; then
  pass "New commit detected on main HEAD: ${POST_COMMIT_SHA:0:8} (was: ${PRE_COMMIT_SHA:0:8})"
elif [[ -z "$PRE_COMMIT_SHA" && -n "$POST_COMMIT_SHA" ]]; then
  pass "Initial commit created on main: ${POST_COMMIT_SHA:0:8}"
else
  fail "main HEAD SHA unchanged after export — commit or push may have failed"
fi

# Verify config files are present in the repository
TREE=$(gh_get "/repos/${GITHUB_OWNER}/${GITHUB_REPO}/git/trees/main?recursive=1" 2>/dev/null || echo "null")
FILE_COUNT=$(echo "$TREE" | jq '[.tree[] | select(.type=="blob")] | length')

if [[ -n "$FILE_COUNT" && "$FILE_COUNT" -gt 0 ]]; then
  pass "Repository contains ${FILE_COUNT} file(s) after initial export"
  echo "[INFO] Sample files:"
  echo "$TREE" | jq -r '[.tree[] | select(.type=="blob")] | .[0:5] | .[] | "         " + .path'
else
  fail "No files found in repository after export — check Cribl Git export settings"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 3 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
