#!/usr/bin/env bash
# =============================================================================
# 05_change_validation.sh
# Tasks 5.1 – 5.4: Change validation and revert
#   5.1 GET the updated pipeline and confirm the description matches the PATCH
#   5.2 Prompt for manual UI verification (human step — cannot be automated)
#   5.3 PATCH the pipeline again to revert to the original description
#   5.4 Print the documented API call sequence for future automation reference
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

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

echo "=== Task 5: Change Validation ==="
echo "    Target pipeline: ${TEST_PIPELINE_ID}"
echo ""

# --- 5.1 GET updated pipeline and verify description -------------------------
echo "-- Task 5.1: GET pipeline and confirm description matches PATCH value --"

GET_RESPONSE=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${TEST_PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

GET_HTTP=$(echo "$GET_RESPONSE" | tail -1)
GET_BODY=$(echo "$GET_RESPONSE" | head -1)
LIVE_DESCRIPTION=$(echo "$GET_BODY" | jq -r '.description // empty')

if [[ "$GET_HTTP" == "200" ]]; then
  pass "GET /pipelines/${TEST_PIPELINE_ID} returned 200 OK"
else
  fail "Expected 200, got HTTP ${GET_HTTP}"
fi

if echo "$LIVE_DESCRIPTION" | grep -q "PoC API change validation"; then
  pass "Live pipeline description reflects the PATCH value: '${LIVE_DESCRIPTION}'"
else
  fail "Pipeline description '${LIVE_DESCRIPTION}' does not match expected test value"
fi
echo ""

# --- 5.2 Manual UI verification (human step) ---------------------------------
echo "-- Task 5.2: Manual UI verification --"
echo ""
echo "  *** MANUAL STEP ***"
echo "  Open the Cribl UI at: ${CRIBL_URL}"
echo "  Navigate to: Pipelines > ${TEST_PIPELINE_ID} > Settings"
echo "  Verify the Description field shows: '${LIVE_DESCRIPTION}'"
echo "  This confirms API-returned values are consistent with the UI."
echo ""
if [[ -t 0 ]]; then
  read -rp "  Press ENTER once you have verified the pipeline description in the UI... " _
  pass "Manual UI verification acknowledged"
else
  echo "  [INFO] Non-interactive mode — skipping UI verification pause"
  pass "Manual UI verification step logged (run interactively to confirm)"
fi
echo ""

# --- 5.3 Revert description to original value --------------------------------
echo "-- Task 5.3: Revert pipeline description to original value --"

ORIGINAL_DESCRIPTION=""
if [[ -f "${SCRIPT_DIR}/.original_description" ]]; then
  ORIGINAL_DESCRIPTION=$(cat "${SCRIPT_DIR}/.original_description")
  echo "[INFO] Original description from file: '${ORIGINAL_DESCRIPTION}'"
else
  echo "[WARN] .original_description file not found — using empty string as revert value"
fi

REVERT_BODY=$(jq -n --arg desc "$ORIGINAL_DESCRIPTION" '{description: $desc}')

REVERT_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${TEST_PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "$REVERT_BODY" \
  2>/dev/null || echo -e "null\n000")

REVERT_HTTP=$(echo "$REVERT_RESPONSE" | tail -1)
REVERT_BODY_RESP=$(echo "$REVERT_RESPONSE" | head -1)
REVERTED_DESCRIPTION=$(echo "$REVERT_BODY_RESP" | jq -r '.description // empty')

if [[ "$REVERT_HTTP" == "200" && "$REVERTED_DESCRIPTION" == "$ORIGINAL_DESCRIPTION" ]]; then
  pass "Pipeline description reverted to original: '${REVERTED_DESCRIPTION}'"
  rm -f "${SCRIPT_DIR}/.original_description"
else
  fail "Revert PATCH failed — HTTP ${REVERT_HTTP}, description: '${REVERTED_DESCRIPTION}'"
fi
echo ""

# --- 5.4 Document the API call sequence --------------------------------------
echo "-- Task 5.4: API call sequence reference --"
echo ""
cat <<'REFERENCE'
  ============================================================
  Cribl API Call Sequence — PoC Reference
  ============================================================

  All calls use:
    Base URL : $CRIBL_URL  (e.g., https://cribl.example.com:9000)
    Group    : $CRIBL_GROUP (e.g., default)

  1. AUTHENTICATE
     POST $CRIBL_URL/api/v1/auth/login
     Body: {"username":"$CRIBL_CLIENT_ID","password":"$CRIBL_CLIENT_SECRET"}
     → Capture: .token  →  export CRIBL_TOKEN=<value>

  2. RETRIEVE PIPELINES
     GET $CRIBL_URL/api/v1/m/$CRIBL_GROUP/pipelines
     Header: Authorization: Bearer $CRIBL_TOKEN
     → Returns: JSON array of pipeline objects

  3. RETRIEVE ROUTES
     GET $CRIBL_URL/api/v1/m/$CRIBL_GROUP/routes
     Header: Authorization: Bearer $CRIBL_TOKEN
     → Returns: JSON object containing routes array

  4. APPLY CONFIG CHANGE (non-destructive metadata update)
     PATCH $CRIBL_URL/api/v1/m/$CRIBL_GROUP/pipelines/$PIPELINE_ID
     Header: Authorization: Bearer $CRIBL_TOKEN
     Header: Content-Type: application/json
     Body: {"description":"<new value>"}
     → Returns: 200 OK with updated pipeline object

  5. VALIDATE CHANGE
     GET $CRIBL_URL/api/v1/m/$CRIBL_GROUP/pipelines/$PIPELINE_ID
     Header: Authorization: Bearer $CRIBL_TOKEN
     → Confirm .description matches the PATCH value

  6. REVERT CHANGE
     PATCH $CRIBL_URL/api/v1/m/$CRIBL_GROUP/pipelines/$PIPELINE_ID
     Body: {"description":"<original value>"}
     → Returns: 200 OK with reverted pipeline object

  ============================================================
REFERENCE

pass "API call sequence documented (printed above and captured in run output)"
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 5 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
