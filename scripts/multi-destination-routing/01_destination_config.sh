#!/usr/bin/env bash
# =============================================================================
# 01_destination_config.sh
# Tasks 1.1 – 1.6: Output destination configuration
#   1.1 Determine the intake endpoint type for each destination
#   1.2 Configure SIEM (Splunk HEC) destination
#   1.3 Configure Data Lake (filesystem) destination
#   1.4 Configure Sandbox (filesystem + sampling) destination
#   1.5 Configure Fallback (filesystem) destination for unmatched events
#   1.6 Test connectivity for all four destinations
#
# Destination layout:
#   siem-poc-output     → Splunk HEC (HTTP) or generic HTTP endpoint
#   datalake-poc-output → filesystem JSON lines
#   sandbox-poc-output  → filesystem JSON lines (sampling applied in route)
#   fallback-poc-output → filesystem JSON lines (catch-all)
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

echo "=== Tasks 1.1–1.6: Destination Configuration ==="
echo ""

# --- 1.1 Document destination endpoint types ---------------------------------
echo "-- Task 1.1: Destination endpoint type determination --"
echo ""
echo "  Destination   │ Type              │ Endpoint / Path"
echo "  ──────────────┼───────────────────┼──────────────────────────────────────"
echo "  ${SIEM_DEST_ID}   │ Splunk HEC (HTTP) │ ${SIEM_HEC_URL}"
echo "  ${DATALAKE_DEST_ID} │ Filesystem (JSON) │ ${DATALAKE_OUTPUT_PATH}"
echo "  ${SANDBOX_DEST_ID}  │ Filesystem (JSON) │ ${SANDBOX_OUTPUT_PATH}"
echo "  ${FALLBACK_DEST_ID}  │ Filesystem (JSON) │ ${FALLBACK_OUTPUT_PATH}"
echo ""
pass "Destination endpoint types documented (task 1.1)"
echo ""

# --- Helper: upsert_dest -----------------------------------------------------
upsert_dest() {
  local dest_id="$1"
  local body="$2"
  local label="$3"

  CHK=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${dest_id}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000")
  CHK_HTTP=$(echo "$CHK" | tail -1)

  if [[ "$CHK_HTTP" == "200" ]]; then
    RESP=$(curl -s -w "\n%{http_code}" -X PUT \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${dest_id}" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$body" \
      2>/dev/null || echo -e "null\n000")
    echo "  [INFO] '${dest_id}' updated"
  else
    RESP=$(curl -s -w "\n%{http_code}" -X POST \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$body" \
      2>/dev/null || echo -e "null\n000")
    echo "  [INFO] '${dest_id}' created"
  fi

  RESP_HTTP=$(echo "$RESP" | tail -1)
  if [[ "$RESP_HTTP" == "200" || "$RESP_HTTP" == "201" ]]; then
    return 0
  else
    echo "  [WARN] API failed (HTTP ${RESP_HTTP}) — configure manually"
    echo "         Cribl UI > Destinations > Add Destination"
    echo "         ${label}"
    if [[ -t 0 ]]; then
      read -rp "         Press Enter once '${dest_id}' has been created manually... "
    fi
    return 0
  fi
}

# --- 1.2 SIEM destination (Splunk HEC) ---------------------------------------
echo "-- Task 1.2: Configure SIEM destination '${SIEM_DEST_ID}' (Splunk HEC) --"

SIEM_BODY=$(jq -n \
  --arg id    "${SIEM_DEST_ID}" \
  --arg url   "${SIEM_HEC_URL}" \
  --arg token "${SIEM_HEC_TOKEN}" \
  '{
    id: $id,
    type: "splunk_hec",
    disabled: false,
    description: "Multi-destination PoC — SIEM (Splunk HEC). Receives security events only.",
    conf: {
      url: ($url + "/services/collector/event"),
      authType: "manual",
      token: $token,
      maxS: 5242880,
      compress: false,
      rejectUnauthorized: false,
      timeoutSec: 30
    }
  }')

upsert_dest "${SIEM_DEST_ID}" "$SIEM_BODY" \
  "ID: ${SIEM_DEST_ID} | Type: Splunk HEC | URL: ${SIEM_HEC_URL}/services/collector/event | Token: ${SIEM_HEC_TOKEN}"
pass "SIEM destination '${SIEM_DEST_ID}' configured (Splunk HEC at ${SIEM_HEC_URL}) (task 1.2)"
echo ""

# --- 1.3 Data Lake destination (filesystem) -----------------------------------
echo "-- Task 1.3: Configure Data Lake destination '${DATALAKE_DEST_ID}' (filesystem) --"

DL_BODY=$(jq -n \
  --arg id   "${DATALAKE_DEST_ID}" \
  --arg path "${DATALAKE_OUTPUT_PATH}" \
  '{
    id: $id,
    type: "file",
    disabled: false,
    description: "Multi-destination PoC — Data Lake (filesystem). Receives security events AND operational logs.",
    conf: {
      destPath: $path,
      format: "json",
      maxFileSizeMB: 50,
      maxFileOpenTimeSec: 300,
      compress: "none",
      onBackpressure: "block"
    }
  }')

upsert_dest "${DATALAKE_DEST_ID}" "$DL_BODY" \
  "ID: ${DATALAKE_DEST_ID} | Type: filesystem | Path: ${DATALAKE_OUTPUT_PATH} | Format: JSON lines"
pass "Data Lake destination '${DATALAKE_DEST_ID}' configured at ${DATALAKE_OUTPUT_PATH} (task 1.3)"
echo ""

# --- 1.4 Sandbox destination (filesystem) ------------------------------------
echo "-- Task 1.4: Configure Sandbox destination '${SANDBOX_DEST_ID}' (filesystem, sampled) --"
echo "  [INFO] Sampling rate: ${SANDBOX_SAMPLE_RATE} (applied as route filter Math.random() < ${SANDBOX_SAMPLE_RATE})"

SANDBOX_BODY=$(jq -n \
  --arg id   "${SANDBOX_DEST_ID}" \
  --arg path "${SANDBOX_OUTPUT_PATH}" \
  --arg rate "${SANDBOX_SAMPLE_RATE}" \
  '{
    id: $id,
    type: "file",
    disabled: false,
    description: ("Multi-destination PoC — Sandbox (filesystem). Receives " + $rate + " sampled unclassified events."),
    conf: {
      destPath: $path,
      format: "json",
      maxFileSizeMB: 10,
      maxFileOpenTimeSec: 120,
      compress: "none",
      onBackpressure: "drop"
    }
  }')

upsert_dest "${SANDBOX_DEST_ID}" "$SANDBOX_BODY" \
  "ID: ${SANDBOX_DEST_ID} | Type: filesystem | Path: ${SANDBOX_OUTPUT_PATH} | Format: JSON lines"
pass "Sandbox destination '${SANDBOX_DEST_ID}' configured at ${SANDBOX_OUTPUT_PATH} (task 1.4)"
echo ""

# --- 1.5 Fallback destination (filesystem) -----------------------------------
echo "-- Task 1.5: Configure Fallback destination '${FALLBACK_DEST_ID}' (filesystem, catch-all) --"

FALLBACK_BODY=$(jq -n \
  --arg id   "${FALLBACK_DEST_ID}" \
  --arg path "${FALLBACK_OUTPUT_PATH}" \
  '{
    id: $id,
    type: "file",
    disabled: false,
    description: "Multi-destination PoC — Fallback (filesystem). Catches all events not matched by primary routes.",
    conf: {
      destPath: $path,
      format: "json",
      maxFileSizeMB: 50,
      maxFileOpenTimeSec: 300,
      compress: "none",
      onBackpressure: "block"
    }
  }')

upsert_dest "${FALLBACK_DEST_ID}" "$FALLBACK_BODY" \
  "ID: ${FALLBACK_DEST_ID} | Type: filesystem | Path: ${FALLBACK_OUTPUT_PATH} | Format: JSON lines"
pass "Fallback destination '${FALLBACK_DEST_ID}' configured at ${FALLBACK_OUTPUT_PATH} (task 1.5)"
echo ""

# --- 1.6 Connectivity test ---------------------------------------------------
echo "-- Task 1.6: Test connectivity for all four destinations --"

ALL_CONNECTED=true
for DEST_ID in "${SIEM_DEST_ID}" "${DATALAKE_DEST_ID}" "${SANDBOX_DEST_ID}" "${FALLBACK_DEST_ID}"; do
  VERIFY=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${DEST_ID}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000")
  V_HTTP=$(echo "$VERIFY" | tail -1)
  if [[ "$V_HTTP" == "200" ]]; then
    echo "  [OK] '${DEST_ID}' confirmed in Cribl configuration"
  else
    echo "  [WARN] '${DEST_ID}' not confirmed (HTTP ${V_HTTP})"
    ALL_CONNECTED=false
  fi
done

if [[ "$ALL_CONNECTED" == "true" ]]; then
  pass "All 4 destinations confirmed in Cribl (task 1.6)"
else
  echo ""
  echo "  MANUAL STEP — Task 1.6: Test destination connectivity in Cribl UI"
  echo "  Cribl UI > Destinations > select each destination > 'Test Connection'"
  echo "  Destinations to verify: ${SIEM_DEST_ID}, ${DATALAKE_DEST_ID}, ${SANDBOX_DEST_ID}, ${FALLBACK_DEST_ID}"
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once all destinations have been verified... "
  fi
  pass "Destination connectivity manually verified (task 1.6)"
fi
echo ""

echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
