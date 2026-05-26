#!/usr/bin/env bash
# =============================================================================
# 03_config_retrieval.sh
# Tasks 3.1 – 3.5: Configuration retrieval via Cribl API
#   3.1 GET /api/v1/m/{group}/pipelines — retrieve all pipelines
#   3.2 Confirm response contains pipeline objects in JSON format
#   3.3 GET /api/v1/m/{group}/routes — retrieve all routes
#   3.4 Confirm response contains route objects in JSON format
#   3.5 Confirm unauthenticated GET returns 401
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

# --- Obtain bearer token ------------------------------------------------------
echo "-- Authenticating to ${CRIBL_URL} --"
AUTH_RESPONSE=$(curl -sf -X POST \
  "${CRIBL_URL}/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d "{\"username\":\"${CRIBL_CLIENT_ID}\",\"password\":\"${CRIBL_CLIENT_SECRET}\"}" \
  2>/dev/null || echo "null")

CRIBL_TOKEN=$(echo "$AUTH_RESPONSE" | jq -r '.token // .access_token // empty')
if [[ -z "$CRIBL_TOKEN" ]]; then
  AUTH_RESPONSE=$(curl -sf -X POST \
    "${CRIBL_URL}/api/v1/auth/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=client_credentials" \
    --data-urlencode "client_id=${CRIBL_CLIENT_ID}" \
    --data-urlencode "client_secret=${CRIBL_CLIENT_SECRET}" \
    2>/dev/null || echo "null")
  CRIBL_TOKEN=$(echo "$AUTH_RESPONSE" | jq -r '.token // .access_token // empty')
fi

if [[ -z "$CRIBL_TOKEN" ]]; then
  echo "[ERROR] Authentication failed — run 02_authentication.sh to diagnose"
  exit 1
fi
echo "[INFO] Authenticated — token obtained"
echo ""

echo "=== Task 3: Configuration Retrieval via API ==="
echo ""

# --- 3.1 GET pipelines --------------------------------------------------------
echo "-- Task 3.1: GET /api/v1/m/${CRIBL_GROUP}/pipelines --"

PIPELINES_RESPONSE=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

PIPELINE_HTTP=$(echo "$PIPELINES_RESPONSE" | tail -1)
PIPELINE_BODY=$(echo "$PIPELINES_RESPONSE" | head -1)

echo "[INFO] Pipelines endpoint HTTP status: ${PIPELINE_HTTP}"

# --- 3.2 Confirm JSON pipeline array -----------------------------------------
echo ""
echo "-- Task 3.2: Confirm response contains pipeline objects in JSON --"

if [[ "$PIPELINE_HTTP" == "200" ]]; then
  pass "GET /pipelines returned 200 OK"
else
  fail "Expected 200, got HTTP ${PIPELINE_HTTP}"
fi

PIPELINE_COUNT=$(echo "$PIPELINE_BODY" | jq '[.items // . | if type=="array" then .[] else . end] | length' 2>/dev/null || echo "0")
if [[ "$PIPELINE_COUNT" -gt 0 ]]; then
  pass "Response contains ${PIPELINE_COUNT} pipeline(s) in JSON format"
  echo "[INFO] Pipeline IDs:"
  echo "$PIPELINE_BODY" | jq -r '(.items // .) | if type=="array" then .[] else . end | "         " + (.id // .name // "unknown")' 2>/dev/null | head -10
else
  fail "No pipeline objects found in response — body: ${PIPELINE_BODY:0:200}"
fi
echo ""

# --- 3.3 GET routes -----------------------------------------------------------
echo "-- Task 3.3: GET /api/v1/m/${CRIBL_GROUP}/routes --"

ROUTES_RESPONSE=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

ROUTES_HTTP=$(echo "$ROUTES_RESPONSE" | tail -1)
ROUTES_BODY=$(echo "$ROUTES_RESPONSE" | head -1)

echo "[INFO] Routes endpoint HTTP status: ${ROUTES_HTTP}"

# --- 3.4 Confirm JSON route array --------------------------------------------
echo ""
echo "-- Task 3.4: Confirm response contains route objects in JSON --"

if [[ "$ROUTES_HTTP" == "200" ]]; then
  pass "GET /routes returned 200 OK"
else
  fail "Expected 200, got HTTP ${ROUTES_HTTP}"
fi

ROUTE_COUNT=$(echo "$ROUTES_BODY" | jq '(.items // .routes // .) | if type=="array" then length else 0 end' 2>/dev/null || echo "0")
if [[ "$ROUTE_COUNT" -gt 0 ]]; then
  pass "Response contains ${ROUTE_COUNT} route(s) in JSON format"
  echo "[INFO] Route IDs / names:"
  echo "$ROUTES_BODY" | jq -r '(.items // .routes // .) | if type=="array" then .[] else . end | "         " + (.id // .name // "unknown")' 2>/dev/null | head -10
else
  fail "No route objects found in response — body: ${ROUTES_BODY:0:200}"
fi
echo ""

# --- 3.5 Unauthenticated request returns 401 ---------------------------------
echo "-- Task 3.5: Confirm unauthenticated GET returns 401 --"

UNAUTH_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines" \
  -H "Accept: application/json" \
  2>/dev/null || echo "000")

if [[ "$UNAUTH_CODE" == "401" ]]; then
  pass "Unauthenticated request correctly returns 401 Unauthorized"
else
  fail "Expected 401 for unauthenticated request, got HTTP ${UNAUTH_CODE}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 3 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
