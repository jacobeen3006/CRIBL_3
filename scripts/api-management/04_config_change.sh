#!/usr/bin/env bash
# =============================================================================
# 04_config_change.sh
# Tasks 4.1 – 4.4: Configuration change via Cribl API
#   4.1 Read the target pipeline to capture its current description (for revert)
#   4.2 PATCH the pipeline's description with a test value
#   4.3 Confirm 200 OK and updated description in the response body
#   4.4 Confirm a malformed JSON payload returns 400 Bad Request
#
# Writes the original description to .original_description so that
# 05_change_validation.sh can revert it.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

TEST_DESCRIPTION="PoC API change validation — $(date -u +%Y-%m-%dT%H:%M:%SZ)"

# --- Authenticate -------------------------------------------------------------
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
[[ -z "$CRIBL_TOKEN" ]] && { echo "[ERROR] Authentication failed"; exit 1; }
echo "[INFO] Authenticated"
echo ""

echo "=== Task 4: Configuration Change via API ==="
echo "    Target pipeline: ${TEST_PIPELINE_ID}"
echo ""

# --- 4.1 Read current pipeline state -----------------------------------------
echo "-- Task 4.1: Read current pipeline state --"

PIPELINE_GET=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${TEST_PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

GET_HTTP=$(echo "$PIPELINE_GET" | tail -1)
GET_BODY=$(echo "$PIPELINE_GET" | head -1)

if [[ "$GET_HTTP" == "200" ]]; then
  ORIGINAL_DESCRIPTION=$(echo "$GET_BODY" | jq -r '.description // empty')
  pass "Pipeline '${TEST_PIPELINE_ID}' retrieved (HTTP 200)"
  echo "[INFO] Current description: '${ORIGINAL_DESCRIPTION}'"
  # Persist original description for the revert step in script 05
  echo "$ORIGINAL_DESCRIPTION" > "${SCRIPT_DIR}/.original_description"
elif [[ "$GET_HTTP" == "404" ]]; then
  fail "Pipeline '${TEST_PIPELINE_ID}' not found (HTTP 404) — update TEST_PIPELINE_ID in config.env"
  exit 1
else
  fail "Failed to read pipeline — HTTP ${GET_HTTP}"
  exit 1
fi
echo ""

# --- 4.2 PATCH pipeline description ------------------------------------------
echo "-- Task 4.2: PATCH pipeline description with test value --"
PATCH_BODY=$(jq -n --arg desc "$TEST_DESCRIPTION" '{description: $desc}')

PATCH_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${TEST_PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "$PATCH_BODY" \
  2>/dev/null || echo -e "null\n000")

PATCH_HTTP=$(echo "$PATCH_RESPONSE" | tail -1)
PATCH_RESP_BODY=$(echo "$PATCH_RESPONSE" | head -1)

echo "[INFO] PATCH HTTP status: ${PATCH_HTTP}"

# --- 4.3 Confirm 200 and updated description in response body ----------------
echo ""
echo "-- Task 4.3: Confirm 200 OK and updated description in response --"

if [[ "$PATCH_HTTP" == "200" ]]; then
  pass "PATCH returned 200 OK"
else
  fail "Expected 200, got HTTP ${PATCH_HTTP} — body: ${PATCH_RESP_BODY:0:200}"
fi

RETURNED_DESCRIPTION=$(echo "$PATCH_RESP_BODY" | jq -r '.description // empty')
if [[ "$RETURNED_DESCRIPTION" == "$TEST_DESCRIPTION" ]]; then
  pass "Response body reflects updated description: '${RETURNED_DESCRIPTION}'"
else
  fail "Response description '${RETURNED_DESCRIPTION}' does not match expected '${TEST_DESCRIPTION}'"
fi
echo ""

# --- 4.4 Malformed JSON payload returns 400 ----------------------------------
echo "-- Task 4.4: Confirm malformed JSON payload returns 400 --"

MALFORMED_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X PATCH \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${TEST_PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Content-Type: application/json" \
  -d '{this is not: valid json' \
  2>/dev/null || echo "000")

if [[ "$MALFORMED_CODE" == "400" ]]; then
  pass "Malformed JSON payload correctly rejected with 400 Bad Request"
else
  fail "Expected 400 for malformed JSON, got HTTP ${MALFORMED_CODE}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 4 Summary: ${PASS} passed, ${FAIL} failed ==="
echo "[INFO] Original description saved to .original_description for revert (task 5.3)"
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
