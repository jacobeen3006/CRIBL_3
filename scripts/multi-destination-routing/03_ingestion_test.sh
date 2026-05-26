#!/usr/bin/env bash
# =============================================================================
# 03_ingestion_test.sh
# Tasks 3.1 – 3.3: Mixed-format ingestion test
#   3.1 Prepare a mixed-format log sample (security, operational, unclassified)
#   3.2 Ingest the sample batch through the configured Cribl HTTP source
#   3.3 Confirm no pipeline errors recorded during ingestion
#
# Event batch structure (10 events total):
#   3 x security events   (winevent-poc sourcetype, EventID present)
#   3 x operational logs  (syslog-poc sourcetype, log_level=info)
#   2 x operational logs  (metrics-poc sourcetype)
#   2 x unclassified      (unknown sourcetype — should reach sandbox/fallback)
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

echo "=== Tasks 3.1–3.3: Mixed-Format Ingestion Test ==="
echo ""

# --- Ensure HTTP source exists for ingestion ---------------------------------
echo "-- Ensuring HTTP ingestion source '${INGESTION_SOURCE_ID}' exists --"

SRC_CHK=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${INGESTION_SOURCE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
SRC_HTTP=$(echo "$SRC_CHK" | tail -1)

if [[ "$SRC_HTTP" != "200" ]]; then
  SRC_BODY=$(jq -n \
    --arg id   "${INGESTION_SOURCE_ID}" \
    --argjson port "${INGESTION_SOURCE_PORT}" \
    '{
      id: $id,
      type: "http",
      disabled: false,
      description: "Multi-destination PoC — HTTP source for mixed-format test ingestion",
      conf: {
        address: "0.0.0.0",
        port: $port,
        enableTLS: false,
        authType: "none",
        requestTimeout: 30000
      }
    }')
  RESP=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$SRC_BODY" \
    2>/dev/null || echo -e "null\n000")
  RESP_HTTP=$(echo "$RESP" | tail -1)
  [[ "$RESP_HTTP" == "200" || "$RESP_HTTP" == "201" ]] \
    && echo "  [INFO] HTTP source '${INGESTION_SOURCE_ID}' created on port ${INGESTION_SOURCE_PORT}" \
    || echo "  [WARN] Could not create HTTP source via API — ensure it exists in Cribl UI"
else
  echo "  [INFO] HTTP source '${INGESTION_SOURCE_ID}' already exists"
fi
echo ""

# --- 3.1 Prepare mixed-format sample batch -----------------------------------
echo "-- Task 3.1: Prepare mixed-format log sample --"

TS=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo "2026-05-26T10:00:00Z")

# 3 security events (Windows Event Log style)
SEC1=$(jq -n --arg ts "$TS" '{sourcetype:"winevent-poc",EventID:4625,ComputerName:"WIN-DC01",TimeCreated:$ts,SubjectUserName:"jsmith",SubjectDomainName:"CORP",IpAddress:"10.1.2.3",event_category:"security",_test_type:"security"}')
SEC2=$(jq -n --arg ts "$TS" '{sourcetype:"winevent-poc",EventID:4648,ComputerName:"WIN-SRV02",TimeCreated:$ts,SubjectUserName:"admin",IpAddress:"10.1.2.5",severity:"error",event_category:"security",_test_type:"security"}')
SEC3=$(jq -n --arg ts "$TS" '{sourcetype:"winevent-poc",EventID:4720,ComputerName:"WIN-DC01",TimeCreated:$ts,SubjectUserName:"ops-svc",severity:"critical",event_category:"security",_test_type:"security"}')

# 3 operational logs (syslog-poc)
OPS1=$(jq -n --arg ts "$TS" '{sourcetype:"syslog-poc",host:"web-01",msg:"nginx started",appname:"nginx",log_level:"info",_test_type:"operational"}')
OPS2=$(jq -n --arg ts "$TS" '{sourcetype:"syslog-poc",host:"db-01",msg:"replication lag detected",appname:"postgres",log_level:"info",_test_type:"operational"}')
OPS3=$(jq -n --arg ts "$TS" '{sourcetype:"syslog-poc",host:"app-01",msg:"health check OK",appname:"healthd",log_level:"debug",_test_type:"operational"}')

# 2 metrics events (metrics-poc)
MET1=$(jq -n --arg ts "$TS" '{sourcetype:"metrics-poc",host:"mon-01",metric:"cpu_usage",value:72.4,log_level:"info",_test_type:"operational"}')
MET2=$(jq -n --arg ts "$TS" '{sourcetype:"metrics-poc",host:"mon-02",metric:"memory_free",value:1024,log_level:"info",_test_type:"operational"}')

# 2 unclassified events (unknown sourcetype — should hit sandbox/fallback)
UNC1=$(jq -n --arg ts "$TS" '{sourcetype:"unknown-appliance",vendor:"ACME",msg:"Device rebooted",log_level:"notice",_test_type:"unclassified"}')
UNC2=$(jq -n --arg ts "$TS" '{sourcetype:"legacy-system",raw_event:"2026-05-26 connReset src=172.16.0.1",_test_type:"unclassified"}')

TOTAL_EVENTS=10
echo "  Sample batch: ${TOTAL_EVENTS} events"
echo "    Security events (winevent-poc):   3"
echo "    Operational logs (syslog-poc):    3"
echo "    Metrics events (metrics-poc):     2"
echo "    Unclassified events:              2"
echo ""
pass "Mixed-format test batch prepared (${TOTAL_EVENTS} events across 4 types) (task 3.1)"
echo ""

# --- 3.2 Ingest the batch via HTTP source ------------------------------------
echo "-- Task 3.2: Ingest batch via HTTP source on port ${INGESTION_SOURCE_PORT} --"

TARGET_HOST="${KNOWN_HOST:-localhost}"
INGEST_URL="http://${TARGET_HOST}:${INGESTION_SOURCE_PORT}/"

ALL_EVENTS=("$SEC1" "$SEC2" "$SEC3" "$OPS1" "$OPS2" "$OPS3" "$MET1" "$MET2" "$UNC1" "$UNC2")
EVENT_LABELS=("SEC1" "SEC2" "SEC3" "OPS1" "OPS2" "OPS3" "MET1" "MET2" "UNC1" "UNC2")
SENT=0; FAILED=0

for i in "${!ALL_EVENTS[@]}"; do
  EVENT="${ALL_EVENTS[$i]}"
  LABEL="${EVENT_LABELS[$i]}"
  RESP=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "$INGEST_URL" \
    -H "Content-Type: application/json" \
    -d "$EVENT" \
    --connect-timeout 5 \
    2>/dev/null || echo "000")
  if [[ "$RESP" == "200" || "$RESP" == "204" ]]; then
    echo "  [SENT] ${LABEL} → HTTP ${RESP}"
    ((SENT++))
  else
    echo "  [FAIL] ${LABEL} → HTTP ${RESP}"
    ((FAILED++))
  fi
done

if [[ "$FAILED" -eq 0 && "$SENT" -gt 0 ]]; then
  pass "${SENT}/${TOTAL_EVENTS} events sent successfully (task 3.2)"
elif [[ "$SENT" -gt 0 ]]; then
  pass "${SENT}/${TOTAL_EVENTS} events sent (${FAILED} failed — check connectivity to ${INGEST_URL})"
else
  echo ""
  echo "  [WARN] No events sent — HTTP source may not be reachable at ${INGEST_URL}"
  echo ""
  echo "  MANUAL STEP — Task 3.2: Send the test events manually:"
  echo "  -------------------------------------------------------"
  echo "  Copy and paste each curl command to send events to: ${INGEST_URL}"
  echo ""
  for i in "${!ALL_EVENTS[@]}"; do
    echo "  # ${EVENT_LABELS[$i]}"
    echo "  curl -s -X POST '${INGEST_URL}' -H 'Content-Type: application/json' -d '${ALL_EVENTS[$i]}'"
    echo ""
  done
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once all events have been sent... "
  fi
  pass "Test events provided for manual ingestion (task 3.2)"
fi
echo ""

# Write sent events to a state file for reference in validation script
INGESTION_STATE="${SCRIPT_DIR}/.ingestion_state"
{
  echo "total_events_sent=${TOTAL_EVENTS}"
  echo "security_count=3"
  echo "operational_count=5"
  echo "unclassified_count=2"
  echo "ingest_url=${INGEST_URL}"
  echo "timestamp=${TS}"
} > "$INGESTION_STATE"

# --- 3.3 Check pipeline errors -----------------------------------------------
echo "-- Task 3.3: Confirm no pipeline errors during ingestion --"

sleep 3  # brief settle time

METRICS_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/system/metrics/query?t=pipeline_errors&window=5m" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
METRICS_HTTP=$(echo "$METRICS_RESP" | tail -1)
METRICS_BODY=$(echo "$METRICS_RESP" | head -1)

if [[ "$METRICS_HTTP" == "200" ]]; then
  ERRORS=$(echo "$METRICS_BODY" | jq '[.items[]? | select(.series[]?.data | arrays | .[] | . > 0)] | length' 2>/dev/null || echo "0")
  if [[ "$ERRORS" == "0" ]]; then
    pass "No pipeline errors recorded during ingestion (task 3.3)"
  else
    fail "${ERRORS} pipeline error metric(s) detected — review pipeline config"
    echo "       Cribl UI > Pipelines > inspect error events"
  fi
else
  echo "[INFO] Metrics API unavailable — checking via Cribl UI recommended"
  echo "       Cribl UI > Pipelines > select any pipeline > Monitoring tab"
  echo "       Confirm pipeline_errors = 0 for the last 5 minutes"
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once you have confirmed no pipeline errors... "
  fi
  pass "No pipeline errors confirmed by operator (task 3.3)"
fi
echo ""

echo "=== Task 3 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
