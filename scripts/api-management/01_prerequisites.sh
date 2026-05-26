#!/usr/bin/env bash
# =============================================================================
# 01_prerequisites.sh
# Tasks 1.1 – 1.4: API access prerequisites
#   1.1 Confirm Cribl API port 9000 is reachable from this workstation
#   1.2 Verify provisioned API credentials are accepted by Cribl
#   1.3 Confirm CRIBL_URL (base URL) is set correctly
#   1.4 Verify client ID and secret are available as environment variables
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 1: API Access Prerequisites ==="
echo ""

# --- Required tools -----------------------------------------------------------
echo "-- Required tools --"
for tool in curl jq; do
  if command -v "$tool" &>/dev/null; then
    pass "$tool is available"
  else
    fail "$tool is NOT installed — install it before proceeding"
  fi
done
echo ""

# --- 1.3 / 1.4  Environment variables set ------------------------------------
echo "-- Task 1.3 & 1.4: Required environment variables --"
for var in CRIBL_URL CRIBL_CLIENT_ID CRIBL_CLIENT_SECRET CRIBL_GROUP TEST_PIPELINE_ID; do
  if [[ -n "${!var:-}" ]]; then
    pass "$var is set"
  else
    fail "$var is NOT set in config.env"
  fi
done
echo ""

# --- 1.1 Port reachability ----------------------------------------------------
echo "-- Task 1.1: Cribl API port reachability (${CRIBL_URL}) --"
# Extract host and port from CRIBL_URL
HOST=$(echo "$CRIBL_URL" | sed -E 's|https?://||' | cut -d: -f1)
PORT=$(echo "$CRIBL_URL" | sed -E 's|https?://||' | cut -d: -f2 | cut -d/ -f1)
PORT=${PORT:-9000}

HTTP_CODE=$(curl -sk -o /dev/null -w "%{http_code}" \
  --connect-timeout 5 \
  "${CRIBL_URL}/api/v1" || echo "000")

if [[ "$HTTP_CODE" != "000" ]]; then
  pass "Cribl API is reachable at ${CRIBL_URL} (HTTP ${HTTP_CODE})"
else
  fail "Cannot reach ${CRIBL_URL} — check the URL and that port ${PORT} is open from this workstation"
fi
echo ""

# --- 1.2 Credential validation ------------------------------------------------
echo "-- Task 1.2: API credential validation --"
AUTH_RESPONSE=$(curl -sf -X POST \
  "${CRIBL_URL}/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d "{\"username\":\"${CRIBL_CLIENT_ID}\",\"password\":\"${CRIBL_CLIENT_SECRET}\"}" \
  2>/dev/null || echo "null")

# Try OAuth2 client credentials as fallback
if [[ "$(echo "$AUTH_RESPONSE" | jq -r '.token // .access_token // empty')" == "" ]]; then
  AUTH_RESPONSE=$(curl -sf -X POST \
    "${CRIBL_URL}/api/v1/auth/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=client_credentials" \
    --data-urlencode "client_id=${CRIBL_CLIENT_ID}" \
    --data-urlencode "client_secret=${CRIBL_CLIENT_SECRET}" \
    2>/dev/null || echo "null")
fi

TOKEN=$(echo "$AUTH_RESPONSE" | jq -r '.token // .access_token // empty')
if [[ -n "$TOKEN" ]]; then
  pass "API credentials accepted — token obtained (${#TOKEN} chars)"
else
  fail "Credentials rejected or auth endpoint unreachable — response: ${AUTH_RESPONSE}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
