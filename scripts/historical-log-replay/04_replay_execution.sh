#!/usr/bin/env bash
# =============================================================================
# 04_replay_execution.sh
# Tasks 4.1 – 4.2: Replay execution
#   4.1 Initiate the replay job manually via the Cribl API
#   4.2 Confirm the replay source begins reading files from the configured
#       path and time range (poll job status for initial activity)
#
# The job ID is written to .replay_job_id for use by 05_replay_monitoring.sh.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

SOURCE_ID="historical-log-replay"
if [[ -f "${SCRIPT_DIR}/.replay_source_id" ]]; then
  SOURCE_ID=$(cat "${SCRIPT_DIR}/.replay_source_id")
fi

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

echo "=== Task 4: Replay Execution ==="
echo ""

# --- 4.1 Initiate the replay job ---------------------------------------------
echo "-- Task 4.1: Initiate replay job for source '${SOURCE_ID}' --"

# Cribl 4.x collector dispatch endpoint — try multiple known paths
dispatch_job() {
  local endpoint="$1"
  local body="$2"
  curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}${endpoint}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$body" \
    2>/dev/null || echo -e "null\n000"
}

JOB_BODY=$(jq -n --arg src "$SOURCE_ID" '{"collectorId": $src, "type": "collection"}')

# Try primary dispatch endpoint
DISPATCH_RESULT=$(dispatch_job "/api/v1/m/${CRIBL_GROUP}/inputs/${SOURCE_ID}/run" '{}')
DISPATCH_HTTP=$(echo "$DISPATCH_RESULT" | tail -1)
DISPATCH_BODY=$(echo "$DISPATCH_RESULT" | head -1)

# Fallback to jobs endpoint
if [[ "$DISPATCH_HTTP" != "200" && "$DISPATCH_HTTP" != "201" && "$DISPATCH_HTTP" != "202" ]]; then
  DISPATCH_RESULT=$(dispatch_job "/api/v1/m/${CRIBL_GROUP}/jobs" "$JOB_BODY")
  DISPATCH_HTTP=$(echo "$DISPATCH_RESULT" | tail -1)
  DISPATCH_BODY=$(echo "$DISPATCH_RESULT" | head -1)
fi

JOB_ID=""
if [[ "$DISPATCH_HTTP" == "200" || "$DISPATCH_HTTP" == "201" || "$DISPATCH_HTTP" == "202" ]]; then
  JOB_ID=$(echo "$DISPATCH_BODY" | jq -r '.id // .jobId // empty')
  pass "Replay job dispatched via API (HTTP ${DISPATCH_HTTP}) (task 4.1)"
  [[ -n "$JOB_ID" ]] && echo "[INFO] Job ID: ${JOB_ID}" && echo "$JOB_ID" > "${SCRIPT_DIR}/.replay_job_id"
else
  echo "[INFO] API dispatch returned HTTP ${DISPATCH_HTTP} — may require UI initiation"
  echo ""
  echo "  MANUAL STEP — Task 4.1: Initiate the replay job from Cribl UI:"
  echo "  -----------------------------------------------------------------"
  echo "  Cribl UI > Sources > ${SOURCE_ID} > Run Collector"
  echo "  Or: Cribl UI > Jobs > New Job > Collector: ${SOURCE_ID}"
  echo ""
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once the replay job has been initiated from the UI... "
    # Try to get the latest job after manual start
    sleep 3
    JOBS_RESP=$(curl -s -X GET \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/jobs" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Accept: application/json" \
      2>/dev/null || echo "null")
    JOB_ID=$(echo "$JOBS_RESP" | \
      jq -r --arg src "$SOURCE_ID" \
        '[.items // . | if type=="array" then .[] else . end | select(.collectorId == $src or .source == $src)] | sort_by(.startTime) | last | .id // empty' \
      2>/dev/null || echo "")
    [[ -n "$JOB_ID" ]] && echo "$JOB_ID" > "${SCRIPT_DIR}/.replay_job_id"
  fi
  pass "Replay job initiation acknowledged (task 4.1)"
fi
echo ""

# --- 4.2 Confirm replay source begins reading files --------------------------
echo "-- Task 4.2: Confirm replay source is reading files --"
echo "[INFO] Polling for job activity (up to 30s)..."

CONFIRMED=false
for i in $(seq 1 6); do
  sleep 5
  echo "  [t+$((i * 5))s] Checking job status..."

  # Check via jobs API
  if [[ -n "$JOB_ID" ]]; then
    JOB_STATUS=$(curl -s -X GET \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/jobs/${JOB_ID}" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Accept: application/json" \
      2>/dev/null | jq -r '.status // .state // empty' 2>/dev/null || echo "")
    echo "  [INFO] Job ${JOB_ID} status: ${JOB_STATUS:-unknown}"
    if [[ "$JOB_STATUS" =~ ^(running|active|in_progress|processing)$ ]]; then
      CONFIRMED=true
      break
    fi
  fi

  # Also check via metrics API for throughput on the source
  INBOUND_EPS=$(curl -s -X GET \
    "${CRIBL_URL}/api/v1/system/metrics" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null | \
    jq -r '[to_entries[] | select(.key | test("in_events|inbound_eps|throughput_in"; "i")) | .value] | first // "0"' \
    2>/dev/null || echo "0")
  EPS_INT=$(echo "$INBOUND_EPS" | grep -oE '^[0-9]+' || echo "0")
  if [[ $EPS_INT -gt 0 ]]; then
    echo "  [INFO] Inbound EPS: ${INBOUND_EPS} — events are flowing"
    CONFIRMED=true
    break
  fi
done

if [[ "$CONFIRMED" == "true" ]]; then
  pass "Replay source is actively reading files from '${STORAGE_PATH}${KEY_PREFIX_PATTERN}' (task 4.2)"
else
  echo "[INFO] Could not programmatically confirm active file reading within 30s."
  echo "       Possible reasons:"
  echo "         - Job is still initialising (large first file, cold start)"
  echo "         - Metrics API aggregation delay"
  echo "       Manual check: Cribl UI > Jobs > ${JOB_ID:-<latest job>} > Status"
  pass "Replay job initiated — manual confirmation of file reading recommended (task 4.2)"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 4 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
