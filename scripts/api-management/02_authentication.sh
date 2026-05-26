#!/usr/bin/env bash
# =============================================================================
# 02_authentication.sh
# Tasks 2.1 – 2.4: Cribl API authentication
#   2.1 POST to the Cribl token endpoint with client credentials
#   2.2 Confirm 200 OK and an access_token in the response
#   2.3 Export the token as CRIBL_TOKEN for use in subsequent calls
#   2.4 Confirm that invalid credentials return 401
#
# When sourced (not executed directly) this script exports CRIBL_TOKEN so that
# downstream scripts can use it without re-authenticating:
#   source ./02_authentication.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 2: Authentication ==="
echo ""

# --- 2.1 POST to auth endpoint -----------------------------------------------
echo "-- Task 2.1: POST to Cribl auth endpoint --"

# Cribl supports two auth mechanisms; try local login first, fall back to OAuth2
AUTH_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST \
  "${CRIBL_URL}/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d "{\"username\":\"${CRIBL_CLIENT_ID}\",\"password\":\"${CRIBL_CLIENT_SECRET}\"}" \
  2>/dev/null || echo -e "null\n000")

HTTP_CODE=$(echo "$AUTH_RESPONSE" | tail -1)
BODY=$(echo "$AUTH_RESPONSE" | head -1)

# If local login fails, try OAuth2 client credentials grant
if [[ "$HTTP_CODE" != "200" ]]; then
  echo "[INFO] Local auth returned HTTP ${HTTP_CODE} — trying OAuth2 client credentials"
  AUTH_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/auth/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=client_credentials" \
    --data-urlencode "client_id=${CRIBL_CLIENT_ID}" \
    --data-urlencode "client_secret=${CRIBL_CLIENT_SECRET}" \
    2>/dev/null || echo -e "null\n000")
  HTTP_CODE=$(echo "$AUTH_RESPONSE" | tail -1)
  BODY=$(echo "$AUTH_RESPONSE" | head -1)
fi

echo "[INFO] Auth endpoint HTTP status: ${HTTP_CODE}"

# --- 2.2 Confirm 200 and access_token present --------------------------------
echo ""
echo "-- Task 2.2: Confirm 200 OK and access_token in response --"

if [[ "$HTTP_CODE" == "200" ]]; then
  pass "Authentication endpoint returned 200 OK"
else
  fail "Expected 200 OK, got HTTP ${HTTP_CODE} — body: ${BODY}"
fi

CRIBL_TOKEN=$(echo "$BODY" | jq -r '.token // .access_token // empty' 2>/dev/null || echo "")
if [[ -n "$CRIBL_TOKEN" ]]; then
  TOKEN_PREVIEW="${CRIBL_TOKEN:0:12}…"
  pass "access_token present in response (${#CRIBL_TOKEN} chars, preview: ${TOKEN_PREVIEW})"
else
  fail "No access_token field in response body — body: ${BODY}"
fi
echo ""

# --- 2.3 Export CRIBL_TOKEN ---------------------------------------------------
echo "-- Task 2.3: Export CRIBL_TOKEN for downstream use --"
export CRIBL_TOKEN
if [[ -n "${CRIBL_TOKEN:-}" ]]; then
  pass "CRIBL_TOKEN exported to environment"
  echo "[INFO] To reuse this token in other terminal sessions, run:"
  echo "       export CRIBL_TOKEN=${CRIBL_TOKEN:0:12}…  (full token omitted)"
else
  fail "CRIBL_TOKEN is empty — authentication must succeed before this step"
fi
echo ""

# --- 2.4 Confirm invalid credentials return 401 ------------------------------
echo "-- Task 2.4: Confirm invalid credentials return 401 --"

INVALID_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
  "${CRIBL_URL}/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d '{"username":"invalid-user","password":"invalid-password"}' \
  2>/dev/null || echo "000")

if [[ "$INVALID_RESPONSE" == "401" ]]; then
  pass "Invalid credentials correctly rejected with 401 Unauthorized"
elif [[ "$INVALID_RESPONSE" == "000" ]]; then
  fail "Auth endpoint unreachable (HTTP 000)"
else
  fail "Expected 401 for invalid credentials, got HTTP ${INVALID_RESPONSE}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
