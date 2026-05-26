#!/usr/bin/env bash
# =============================================================================
# 03_destination_route_config.sh
# Tasks 3.1 – 3.2: Test destination and routing configuration
#   3.1 Verify or create the dedicated test destination for replayed events
#   3.2 Create a Cribl route that directs replay source events to the test
#       destination (and only the test destination)
#
# The test destination ID is configured via TEST_DESTINATION_ID in config.env.
# The script verifies the destination exists; if not, it creates a DevNull
# destination as a safe fallback and prompts for manual replacement.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

ROUTE_ID="replay-to-test-dest"
SOURCE_ID="historical-log-replay"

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

echo "=== Task 3: Test Destination and Route Configuration ==="
echo ""

# --- 3.1 Verify the test destination exists ----------------------------------
echo "-- Task 3.1: Verify test destination '${TEST_DESTINATION_ID}' --"

DEST_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${TEST_DESTINATION_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
DEST_HTTP=$(echo "$DEST_RESP" | tail -1)
DEST_BODY=$(echo "$DEST_RESP" | head -1)

if [[ "$DEST_HTTP" == "200" ]]; then
  DEST_TYPE=$(echo "$DEST_BODY" | jq -r '.type // "unknown"')
  pass "Test destination '${TEST_DESTINATION_ID}' exists (type: ${DEST_TYPE}) (task 3.1)"
else
  echo "[WARN] Destination '${TEST_DESTINATION_ID}' not found (HTTP ${DEST_HTTP})"
  echo "[INFO] Creating a DevNull destination as safe PoC fallback..."

  DEVNULL_BODY=$(jq -n \
    --arg id "${TEST_DESTINATION_ID}" \
    '{
      id: $id,
      type: "devnull",
      disabled: false,
      description: "PoC replay test destination — created by 03_destination_route_config.sh"
    }')

  CREATE_RESP=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$DEVNULL_BODY" \
    2>/dev/null || echo -e "null\n000")
  CREATE_HTTP=$(echo "$CREATE_RESP" | tail -1)

  if [[ "$CREATE_HTTP" == "200" || "$CREATE_HTTP" == "201" ]]; then
    pass "DevNull destination '${TEST_DESTINATION_ID}' created as safe test target (task 3.1)"
    echo "[INFO] Replace this destination in Cribl UI with a real test output if needed."
  else
    fail "Could not create test destination — HTTP ${CREATE_HTTP}"
    echo "      Create a destination manually in Cribl UI > Routing > Output Destinations"
    echo "      and set TEST_DESTINATION_ID in config.env to its ID."
  fi
fi
echo ""

# --- 3.2 Create the replay route ---------------------------------------------
echo "-- Task 3.2: Configure route from '${SOURCE_ID}' to '${TEST_DESTINATION_ID}' --"

# Get current routes
ROUTES_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
ROUTES_HTTP=$(echo "$ROUTES_RESP" | tail -1)
ROUTES_BODY=$(echo "$ROUTES_RESP" | head -1)

if [[ "$ROUTES_HTTP" != "200" ]]; then
  fail "Could not retrieve routes — HTTP ${ROUTES_HTTP}"
  echo ""
  echo "=== Task 3 Summary: ${PASS} passed, ${FAIL} failed ==="
  exit 1
fi

# Check if our route already exists
EXISTING_ROUTE=$(echo "$ROUTES_BODY" | \
  jq -r --arg rid "$ROUTE_ID" '.routes // [] | .[] | select(.id == $rid) | .id' \
  2>/dev/null | head -1)

if [[ -n "$EXISTING_ROUTE" ]]; then
  pass "Route '${ROUTE_ID}' already exists (task 3.2)"
else
  # Build the new route entry
  NEW_ROUTE=$(jq -n \
    --arg id "$ROUTE_ID" \
    --arg src "$SOURCE_ID" \
    --arg dest "$TEST_DESTINATION_ID" \
    '{
      id: $id,
      name: "Replay to test destination",
      filter: ("__inputId == '" + $src + "'"),
      output: $dest,
      final: true,
      disabled: false,
      description: "Routes historical-log-replay collector events to the dedicated test destination"
    }')

  # Prepend the new route to the routes array
  UPDATED_ROUTES=$(echo "$ROUTES_BODY" | \
    jq --argjson nr "$NEW_ROUTE" '.routes = [$nr] + (.routes // [])')

  PUT_RESP=$(curl -s -w "\n%{http_code}" -X PUT \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$UPDATED_ROUTES" \
    2>/dev/null || echo -e "null\n000")
  PUT_HTTP=$(echo "$PUT_RESP" | tail -1)

  if [[ "$PUT_HTTP" == "200" ]]; then
    pass "Route '${ROUTE_ID}' created — replay events routed to '${TEST_DESTINATION_ID}' (task 3.2)"
  else
    fail "Failed to create route — HTTP ${PUT_HTTP}"
    echo "[INFO] Manual fallback: add a route in Cribl UI > Routing > Routes"
    echo "         Filter:      __inputId == '${SOURCE_ID}'"
    echo "         Destination: ${TEST_DESTINATION_ID}"
    echo "         Final:       true"
  fi
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 3 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
