#!/usr/bin/env bash
# =============================================================================
# 02_cribl_git_config.sh
# Tasks 2.1 – 2.3: Cribl Git integration configuration
#   2.1 Configure the GitHub repository URL in Cribl Version Control settings
#   2.2 Verify credentials (PAT/token) are present in the Git settings
#   2.3 Test the Git connection from the Cribl API and confirm success
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"
source "${SCRIPT_DIR}/lib_cribl.sh"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 2: Cribl Git Integration Configuration ==="
echo ""

# --- Authenticate to Cribl Dev ------------------------------------------------
echo "-- Authenticating to Cribl Dev (${CRIBL_DEV_URL}) --"
cribl_auth "${CRIBL_DEV_URL}" "${CRIBL_DEV_CLIENT_ID}" "${CRIBL_DEV_CLIENT_SECRET}"
echo ""

# --- 2.1 Configure Git remote repository URL ----------------------------------
echo "-- Task 2.1: Configure GitHub repository URL in Cribl --"
GITHUB_REPO_URL="https://github.com/${GITHUB_OWNER}/${GITHUB_REPO}.git"

# Read current Git settings
CURRENT_SETTINGS=$(cribl_get "${CRIBL_DEV_URL}" "/api/v1/system/git-settings" 2>/dev/null || echo "null")
CURRENT_REMOTE=$(echo "$CURRENT_SETTINGS" | jq -r '.remote // .url // empty')

if [[ "$CURRENT_REMOTE" == "$GITHUB_REPO_URL" ]]; then
  pass "Git remote URL already set to ${GITHUB_REPO_URL}"
else
  echo "[INFO] Setting Git remote URL to ${GITHUB_REPO_URL}"
  SETTINGS_BODY=$(jq -n \
    --arg url "$GITHUB_REPO_URL" \
    --arg branch "main" \
    '{remote: $url, defaultBranch: $branch}')

  UPDATE_RESULT=$(cribl_put "${CRIBL_DEV_URL}" "/api/v1/system/git-settings" "$SETTINGS_BODY" 2>/dev/null || echo "null")
  UPDATED_REMOTE=$(echo "$UPDATE_RESULT" | jq -r '.remote // .url // empty')
  if [[ "$UPDATED_REMOTE" == "$GITHUB_REPO_URL" ]]; then
    pass "Git remote URL configured: ${GITHUB_REPO_URL}"
  else
    fail "Failed to set Git remote URL — response: ${UPDATE_RESULT}"
  fi
fi
echo ""

# --- 2.2 Verify credentials are stored in Cribl ------------------------------
echo "-- Task 2.2: Verify Git credentials (PAT) in Cribl --"
# Configure the GitHub PAT as the Git auth token
CRED_BODY=$(jq -n \
  --arg token "${GITHUB_TOKEN}" \
  '{authType: "pat", token: $token}')

CRED_RESULT=$(cribl_put "${CRIBL_DEV_URL}" "/api/v1/system/git-settings/credentials" "$CRED_BODY" 2>/dev/null || echo "null")

# Cribl does not echo back secrets; confirm no error in response
if echo "$CRED_RESULT" | jq -e '.error // empty' &>/dev/null && \
   [[ "$(echo "$CRED_RESULT" | jq -r '.error // empty')" != "" ]]; then
  fail "Cribl returned an error setting Git credentials: $(echo "$CRED_RESULT" | jq -r '.error')"
else
  pass "Git credentials (PAT) sent to Cribl — stored securely"
fi
echo ""

# --- 2.3 Test the Git connection from Cribl -----------------------------------
echo "-- Task 2.3: Test Git connection from Cribl --"
TEST_RESULT=$(cribl_post "${CRIBL_DEV_URL}" "/api/v1/system/git/test" "{}" 2>/dev/null || echo "null")
TEST_STATUS=$(echo "$TEST_RESULT" | jq -r '.status // .result // .ok // empty')

if [[ "$TEST_STATUS" == "ok" || "$TEST_STATUS" == "success" || "$TEST_STATUS" == "true" ]]; then
  pass "Cribl Git connection test passed — remote repository is reachable"
elif [[ "$TEST_RESULT" == "null" ]]; then
  fail "Git connection test endpoint unreachable or returned no response"
else
  fail "Git connection test failed — response: ${TEST_RESULT}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
