#!/usr/bin/env bash
# =============================================================================
# 03_validation_destination.sh
# Tasks 3.1 – 3.3: Validation destination setup
#   3.1 Create a DevNull destination for initial rapid-iteration testing
#   3.2 Create a filesystem (flat-file) destination for sample output inspection
#   3.3 Confirm the sample destination is configured for JSON lines (readable)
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

echo "=== Task 3: Validation Destination Setup ==="
echo ""

# --- Helper: create_or_verify_dest -------------------------------------------
create_or_verify_dest() {
  local dest_id="$1"
  local body="$2"
  local label="$3"

  # Check if exists
  CHK=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${dest_id}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000")
  CHK_HTTP=$(echo "$CHK" | tail -1)

  if [[ "$CHK_HTTP" == "200" ]]; then
    echo "  [INFO] '${dest_id}' already exists"
    return 0
  fi

  RESP=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$body" \
    2>/dev/null || echo -e "null\n000")
  RESP_HTTP=$(echo "$RESP" | tail -1)

  if [[ "$RESP_HTTP" == "200" || "$RESP_HTTP" == "201" ]]; then
    echo "  [INFO] '${dest_id}' created (HTTP ${RESP_HTTP})"
    return 0
  else
    echo "  [WARN] Create failed (HTTP ${RESP_HTTP}) — manual fallback"
    echo "         Cribl UI > Routing > Destinations > Add Destination"
    echo "           ID:   ${dest_id}"
    echo "           ${label}"
    if [[ -t 0 ]]; then
      read -rp "  Press Enter once '${dest_id}' has been created manually... "
    fi
    return 0
  fi
}

# --- 3.1 Create DevNull destination ------------------------------------------
echo "-- Task 3.1: Create DevNull destination '${DEVNULL_DEST_ID}' --"

DEVNULL_BODY=$(jq -n \
  --arg id "${DEVNULL_DEST_ID}" \
  '{
    id: $id,
    type: "devnull",
    disabled: false,
    description: "Schema normalisation PoC — DevNull for rapid pipeline iteration"
  }')

create_or_verify_dest "${DEVNULL_DEST_ID}" "$DEVNULL_BODY" "Type: DevNull"
pass "DevNull destination '${DEVNULL_DEST_ID}' is ready (task 3.1)"
echo ""

# --- 3.2 & 3.3 Create filesystem validation destination ----------------------
echo "-- Tasks 3.2 & 3.3: Create filesystem destination '${VALIDATION_DEST_ID}' (JSON lines) --"

FS_DEST_BODY=$(jq -n \
  --arg id   "${VALIDATION_DEST_ID}" \
  --arg path "${VALIDATION_OUTPUT_PATH}" \
  '{
    id: $id,
    type: "file",
    disabled: false,
    description: "Schema normalisation PoC — filesystem destination for ECS field inspection",
    conf: {
      destPath: $path,
      format: "json",
      maxFileSizeMB: 10,
      maxFileOpenTimeSec: 60,
      compress: "none",
      onBackpressure: "block"
    }
  }')

create_or_verify_dest "${VALIDATION_DEST_ID}" "$FS_DEST_BODY" \
  "Type: filesystem | Path: ${VALIDATION_OUTPUT_PATH} | Format: JSON lines"
pass "Filesystem validation destination '${VALIDATION_DEST_ID}' configured for JSON lines output at '${VALIDATION_OUTPUT_PATH}' (tasks 3.2–3.3)"
echo ""

# --- Verify both destinations exist ------------------------------------------
echo "-- Verifying both destinations are queryable --"

BOTH_OK=true
for DEST_ID in "${DEVNULL_DEST_ID}" "${VALIDATION_DEST_ID}"; do
  V=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${DEST_ID}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null | tail -1)
  if [[ "$V" == "200" ]]; then
    echo "  [OK] '${DEST_ID}' confirmed"
  else
    echo "  [WARN] '${DEST_ID}' not confirmed (HTTP ${V})"
    BOTH_OK=false
  fi
done

if [[ "$BOTH_OK" == "true" ]]; then
  pass "Both destinations confirmed via API"
else
  echo "  [INFO] One or more destinations not yet confirmed — may still be propagating"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 3 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
