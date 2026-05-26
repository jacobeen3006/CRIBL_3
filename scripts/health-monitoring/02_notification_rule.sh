#!/usr/bin/env bash
# =============================================================================
# 02_notification_rule.sh
# Tasks 2.1 – 2.4: Notification rule configuration
#   2.1 Confirm Admin > Notifications API is reachable and list existing rules
#   2.2 Create a notification rule triggered by drop rate > 0 for N seconds
#   2.3 Configure the notification target (log, email, or Slack)
#   2.4 Save and enable the notification rule; confirm it is active
#
# The rule ID is written to .notification_rule_id for use by the back-pressure
# test script (03) when confirming the alert fires.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

RULE_NAME="poc-health-alert-drop-rate"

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

echo "=== Task 2: Notification Rule Configuration ==="
echo ""

# --- 2.1 List existing notification rules ------------------------------------
echo "-- Task 2.1: List existing notification rules --"

EXISTING=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/system/notifications" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

EXISTING_HTTP=$(echo "$EXISTING" | tail -1)
EXISTING_BODY=$(echo "$EXISTING" | head -1)

if [[ "$EXISTING_HTTP" == "200" ]]; then
  RULE_COUNT=$(echo "$EXISTING_BODY" | jq '[.items // . | if type=="array" then .[] else . end] | length' 2>/dev/null || echo "0")
  pass "Notifications API reachable — ${RULE_COUNT} existing rule(s)"
  echo "[INFO] Existing rules:"
  echo "$EXISTING_BODY" | jq -r '(.items // .) | if type=="array" then .[] else . end | "         " + (.id // .name // "unknown")' 2>/dev/null | head -5
else
  fail "Notifications API returned HTTP ${EXISTING_HTTP}"
fi
echo ""

# --- 2.2 & 2.3 Create notification rule (drop rate > 0, target = log/email/Slack) ---
echo "-- Task 2.2 & 2.3: Create drop rate notification rule (target: ${ALERT_TARGET_TYPE}) --"

# Build target configuration based on ALERT_TARGET_TYPE
case "$ALERT_TARGET_TYPE" in
  slack)
    TARGET_CONFIG='{"type":"slack","channel":"#cribl-alerts"}'
    ;;
  email)
    TARGET_CONFIG='{"type":"email","recipients":["ops@example.com"]}'
    ;;
  log|*)
    TARGET_CONFIG='{"type":"log"}'
    ;;
esac

RULE_BODY=$(jq -n \
  --arg id "$RULE_NAME" \
  --arg desc "PoC health alert: drop rate > 0 sustained for ${ALERT_THRESHOLD_SECONDS}s" \
  --argjson target "$(echo "$TARGET_CONFIG")" \
  --argjson threshold "${ALERT_THRESHOLD_SECONDS}" \
  '{
    id: $id,
    description: $desc,
    enabled: true,
    condition: {
      type: "drop_rate",
      operator: "gt",
      value: 0,
      sustainedSeconds: $threshold
    },
    targets: [$target]
  }')

# Check if rule already exists; update if so, create if not
EXISTING_RULE=$(echo "$EXISTING_BODY" | \
  jq -r --arg name "$RULE_NAME" '(.items // .) | if type=="array" then .[] else . end | select(.id == $name) | .id' \
  2>/dev/null || echo "")

if [[ -n "$EXISTING_RULE" ]]; then
  echo "[INFO] Rule '${RULE_NAME}' already exists — updating it"
  UPSERT_RESULT=$(curl -s -w "\n%{http_code}" -X PUT \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/system/notifications/${RULE_NAME}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$RULE_BODY" \
    2>/dev/null || echo -e "null\n000")
else
  UPSERT_RESULT=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/system/notifications" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$RULE_BODY" \
    2>/dev/null || echo -e "null\n000")
fi

UPSERT_HTTP=$(echo "$UPSERT_RESULT" | tail -1)
UPSERT_BODY=$(echo "$UPSERT_RESULT" | head -1)

if [[ "$UPSERT_HTTP" == "200" || "$UPSERT_HTTP" == "201" ]]; then
  RULE_ID=$(echo "$UPSERT_BODY" | jq -r '.id // empty')
  pass "Notification rule '${RULE_ID:-${RULE_NAME}}' created/updated (HTTP ${UPSERT_HTTP})"
  echo "$RULE_ID" > "${SCRIPT_DIR}/.notification_rule_id"
else
  fail "Failed to create notification rule — HTTP ${UPSERT_HTTP} — body: ${UPSERT_BODY:0:200}"
fi
echo ""

# --- 2.4 Confirm rule is enabled and active ----------------------------------
echo "-- Task 2.4: Confirm rule is saved and enabled --"

CHECK_RESULT=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/system/notifications/${RULE_NAME}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

CHECK_HTTP=$(echo "$CHECK_RESULT" | tail -1)
CHECK_BODY=$(echo "$CHECK_RESULT" | head -1)
ENABLED=$(echo "$CHECK_BODY" | jq -r '.enabled // false')

if [[ "$CHECK_HTTP" == "200" && "$ENABLED" == "true" ]]; then
  pass "Rule '${RULE_NAME}' is saved and enabled — will fire when drop rate > 0 for ${ALERT_THRESHOLD_SECONDS}s"
else
  fail "Rule check failed — HTTP ${CHECK_HTTP}, enabled: ${ENABLED}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
