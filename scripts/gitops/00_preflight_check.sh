#!/usr/bin/env bash
# =============================================================================
# 00_preflight_check.sh
# Verify all required tools are installed and configured, and that Cribl and
# GitHub are reachable before any testing scripts are run.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0
FAIL=0

pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Preflight Check ==="
echo ""

# --- Required CLI tools -------------------------------------------------------
echo "-- Required tools --"
for tool in curl jq git; do
  if command -v "$tool" &>/dev/null; then
    pass "$tool is available ($(command -v "$tool"))"
  else
    fail "$tool is NOT installed — install it before proceeding"
  fi
done
echo ""

# --- Environment variables ----------------------------------------------------
echo "-- Environment variables --"
REQUIRED_VARS=(
  CRIBL_DEV_URL CRIBL_DEV_CLIENT_ID CRIBL_DEV_CLIENT_SECRET CRIBL_DEV_GROUP
  CRIBL_PROD_URL CRIBL_PROD_CLIENT_ID CRIBL_PROD_CLIENT_SECRET CRIBL_PROD_GROUP
  GITHUB_TOKEN GITHUB_OWNER GITHUB_REPO GITHUB_CONFIG_PATH
  TEST_PIPELINE_ID
)
for var in "${REQUIRED_VARS[@]}"; do
  if [[ -n "${!var:-}" ]]; then
    pass "$var is set"
  else
    fail "$var is NOT set in config.env"
  fi
done
echo ""

# --- Cribl Dev connectivity ---------------------------------------------------
echo "-- Cribl Dev API reachability (${CRIBL_DEV_URL}) --"
HTTP_CODE=$(curl -sk -o /dev/null -w "%{http_code}" \
  "${CRIBL_DEV_URL}/api/v1/auth/token" \
  -X POST \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "grant_type=client_credentials" \
  --data-urlencode "client_id=${CRIBL_DEV_CLIENT_ID}" \
  --data-urlencode "client_secret=${CRIBL_DEV_CLIENT_SECRET}" || echo "000")

if [[ "$HTTP_CODE" == "200" ]]; then
  pass "Cribl Dev authentication endpoint reachable and credentials valid (HTTP 200)"
elif [[ "$HTTP_CODE" == "401" ]]; then
  fail "Cribl Dev credentials rejected (HTTP 401) — check CRIBL_DEV_CLIENT_ID and CRIBL_DEV_CLIENT_SECRET"
elif [[ "$HTTP_CODE" == "000" ]]; then
  fail "Cribl Dev URL is unreachable — check CRIBL_DEV_URL and network connectivity"
else
  fail "Cribl Dev returned unexpected HTTP ${HTTP_CODE}"
fi
echo ""

# --- Cribl Prod connectivity --------------------------------------------------
echo "-- Cribl Prod API reachability (${CRIBL_PROD_URL}) --"
HTTP_CODE=$(curl -sk -o /dev/null -w "%{http_code}" \
  "${CRIBL_PROD_URL}/api/v1/auth/token" \
  -X POST \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "grant_type=client_credentials" \
  --data-urlencode "client_id=${CRIBL_PROD_CLIENT_ID}" \
  --data-urlencode "client_secret=${CRIBL_PROD_CLIENT_SECRET}" || echo "000")

if [[ "$HTTP_CODE" == "200" ]]; then
  pass "Cribl Prod authentication endpoint reachable and credentials valid (HTTP 200)"
elif [[ "$HTTP_CODE" == "401" ]]; then
  fail "Cribl Prod credentials rejected (HTTP 401) — check CRIBL_PROD_CLIENT_ID and CRIBL_PROD_CLIENT_SECRET"
elif [[ "$HTTP_CODE" == "000" ]]; then
  fail "Cribl Prod URL is unreachable — check CRIBL_PROD_URL and network connectivity"
else
  fail "Cribl Prod returned unexpected HTTP ${HTTP_CODE}"
fi
echo ""

# --- GitHub API connectivity --------------------------------------------------
echo "-- GitHub API reachability --"
GH_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" \
  -H "Authorization: Bearer ${GITHUB_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/${GITHUB_OWNER}/${GITHUB_REPO}" || echo "000")

if [[ "$GH_RESPONSE" == "200" ]]; then
  pass "GitHub repo ${GITHUB_OWNER}/${GITHUB_REPO} is accessible"
elif [[ "$GH_RESPONSE" == "401" || "$GH_RESPONSE" == "403" ]]; then
  fail "GitHub token rejected (HTTP ${GH_RESPONSE}) — check GITHUB_TOKEN"
elif [[ "$GH_RESPONSE" == "404" ]]; then
  fail "GitHub repo not found (HTTP 404) — check GITHUB_OWNER and GITHUB_REPO"
elif [[ "$GH_RESPONSE" == "000" ]]; then
  fail "GitHub API unreachable — check network connectivity"
else
  fail "GitHub API returned unexpected HTTP ${GH_RESPONSE}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Preflight Summary ==="
echo "  Passed : ${PASS}"
echo "  Failed : ${FAIL}"
echo ""
if [[ "$FAIL" -gt 0 ]]; then
  echo "One or more preflight checks failed. Resolve issues before running test scripts."
  exit 1
else
  echo "All preflight checks passed. Environment is ready."
  exit 0
fi
