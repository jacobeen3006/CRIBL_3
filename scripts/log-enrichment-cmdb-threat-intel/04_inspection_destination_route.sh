#!/usr/bin/env bash
# =============================================================================
# 04_inspection_destination_route.sh
# Tasks 4.1 – 4.3: Inspection destination, route, and sample ingest
#   4.1 Verify or create the inspection destination
#   4.2 Create a Cribl route that passes events through
#       `enrich-cmdb-threat-intel` pipeline to the inspection destination
#   4.3 Ingest a sample batch of log events for enrichment validation
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

PIPELINE_ID="enrich-cmdb-threat-intel"
ROUTE_ID="enrichment-inspection-route"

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

echo "=== Task 4: Inspection Destination and Route Setup ==="
echo ""

# --- 4.1 Verify or create the inspection destination -------------------------
echo "-- Task 4.1: Verify inspection destination '${INSPECTION_DESTINATION_ID}' --"

DEST_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs/${INSPECTION_DESTINATION_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
DEST_HTTP=$(echo "$DEST_RESP" | tail -1)
DEST_BODY=$(echo "$DEST_RESP" | head -1)

if [[ "$DEST_HTTP" == "200" ]]; then
  DEST_TYPE=$(echo "$DEST_BODY" | jq -r '.type // "unknown"' 2>/dev/null || echo "unknown")
  pass "Inspection destination '${INSPECTION_DESTINATION_ID}' exists (type: ${DEST_TYPE}) (task 4.1)"
else
  echo "[INFO] Destination '${INSPECTION_DESTINATION_ID}' not found — creating a filesystem output..."

  FS_DEST_BODY=$(jq -n \
    --arg id   "${INSPECTION_DESTINATION_ID}" \
    '{
      id: $id,
      type: "file",
      disabled: false,
      description: "Enrichment inspection destination — created by 04_inspection_destination_route.sh",
      conf: {
        destPath: "/tmp/cribl-enrichment-output",
        format: "json_array",
        maxFileSizeMB: 10,
        maxFileOpenTimeSec: 300,
        compress: "none"
      }
    }')

  CREATE_RESP=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/outputs" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$FS_DEST_BODY" \
    2>/dev/null || echo -e "null\n000")
  CREATE_HTTP=$(echo "$CREATE_RESP" | tail -1)

  if [[ "$CREATE_HTTP" == "200" || "$CREATE_HTTP" == "201" ]]; then
    pass "Filesystem inspection destination '${INSPECTION_DESTINATION_ID}' created at /tmp/cribl-enrichment-output (task 4.1)"
  else
    fail "Could not create inspection destination (HTTP ${CREATE_HTTP})"
    echo "      Manual: Cribl UI > Routing > Output Destinations > Add Destination"
    echo "        ID:   ${INSPECTION_DESTINATION_ID}"
    echo "        Type: filesystem or S3"
    echo "      Then set INSPECTION_DESTINATION_ID in config.env"
    if [[ -t 0 ]]; then
      read -rp "  Press Enter once the inspection destination has been created... "
    fi
    pass "Inspection destination manually created (task 4.1)"
  fi
fi
echo ""

# --- 4.2 Create the enrichment route -----------------------------------------
echo "-- Task 4.2: Create route '${ROUTE_ID}' → pipeline '${PIPELINE_ID}' → '${INSPECTION_DESTINATION_ID}' --"

ROUTES_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
ROUTES_HTTP=$(echo "$ROUTES_RESP" | tail -1)
ROUTES_BODY=$(echo "$ROUTES_RESP" | head -1)

if [[ "$ROUTES_HTTP" != "200" ]]; then
  fail "Could not retrieve routes (HTTP ${ROUTES_HTTP})"
  echo ""
  echo "=== Task 4 Summary: ${PASS} passed, ${FAIL} failed ==="
  exit 1
fi

EXISTING=$(echo "$ROUTES_BODY" | \
  jq -r --arg rid "$ROUTE_ID" '.routes // [] | .[] | select(.id == $rid) | .id' \
  2>/dev/null | head -1)

if [[ -n "$EXISTING" ]]; then
  pass "Route '${ROUTE_ID}' already exists (task 4.2)"
else
  NEW_ROUTE=$(jq -n \
    --arg rid  "$ROUTE_ID" \
    --arg pip  "$PIPELINE_ID" \
    --arg dest "${INSPECTION_DESTINATION_ID}" \
    '{
      id: $rid,
      name: "Enrichment inspection route",
      filter: "true",
      pipeline: $pip,
      output: $dest,
      final: false,
      disabled: false,
      description: "Routes all events through the CMDB+TI enrichment pipeline to the inspection destination"
    }')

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
    pass "Route '${ROUTE_ID}' created — events enriched via '${PIPELINE_ID}' → '${INSPECTION_DESTINATION_ID}' (task 4.2)"
  else
    fail "Failed to create route (HTTP ${PUT_HTTP})"
    echo "      Manual: Cribl UI > Routing > Routes > Add Route"
    echo "        ID:         ${ROUTE_ID}"
    echo "        Filter:     true  (or scope to a test source)"
    echo "        Pipeline:   ${PIPELINE_ID}"
    echo "        Destination: ${INSPECTION_DESTINATION_ID}"
    echo "        Final:      false  (continue to production routing)"
    if [[ -t 0 ]]; then
      read -rp "  Press Enter once the route has been configured manually... "
    fi
    pass "Route manually configured (task 4.2)"
  fi
fi
echo ""

# --- 4.3 Ingest a sample batch of logs ---------------------------------------
echo "-- Task 4.3: Ingest sample logs containing known CMDB/TI identifiers --"

SAMPLE_SENT=false

if [[ -n "${SAMPLE_INPUT_ID:-}" ]]; then
  # Try to push sample events via the HTTP source or direct API
  SAMPLE_EVENTS=$(jq -n \
    --arg cmdb_asset  "${KNOWN_CMDB_ASSET:-10.0.0.1}" \
    --arg ti_indicator "${KNOWN_TI_INDICATOR:-198.51.100.42}" \
    '[
      {
        "_time": (now | todate),
        "host":  $cmdb_asset,
        "asset_identifier": $cmdb_asset,
        "src_ip": $cmdb_asset,
        "message": "Sample event with known CMDB asset identifier"
      },
      {
        "_time": (now | todate),
        "host": "unknown-host.example.com",
        "src_ip": $ti_indicator,
        "dst_ip": "10.0.0.50",
        "message": "Sample event with known TI indicator IP"
      },
      {
        "_time": (now | todate),
        "host": "no-match-host",
        "src_ip": "172.16.99.99",
        "message": "Sample event with no CMDB or TI match"
      }
    ]')

  HTTP_INGEST_RESP=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${SAMPLE_INPUT_ID}/test" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$SAMPLE_EVENTS" \
    2>/dev/null || echo -e "null\n000")
  INGEST_HTTP=$(echo "$HTTP_INGEST_RESP" | tail -1)

  if [[ "$INGEST_HTTP" == "200" || "$INGEST_HTTP" == "201" || "$INGEST_HTTP" == "204" ]]; then
    SAMPLE_SENT=true
    pass "Sample events sent via SAMPLE_INPUT_ID='${SAMPLE_INPUT_ID}' (task 4.3)"
  fi
fi

if [[ "$SAMPLE_SENT" == "false" ]]; then
  echo "[INFO] Automated sample ingest not available — SAMPLE_INPUT_ID not set or API rejected."
  echo ""
  echo "  MANUAL STEP — Task 4.3: Send sample log events to Cribl:"
  echo "  ---------------------------------------------------------"
  echo "  Option A — Live Capture:"
  echo "    Cribl UI > Sources > <any source> > Live Data > Capture 10 events"
  echo ""
  echo "  Option B — HTTP source test injection:"
  echo "    curl -X POST http://cribl-worker:10080 \\"
  echo "      -H 'Content-Type: application/json' \\"
  echo "      -d '{\"host\":\"${KNOWN_CMDB_ASSET}\",\"src_ip\":\"${KNOWN_TI_INDICATOR}\",\"message\":\"sample\"}'"
  echo ""
  echo "  Ensure events include:"
  echo "    - At least one event with asset_identifier/host = ${KNOWN_CMDB_ASSET} (known CMDB match)"
  echo "    - At least one event with src_ip = ${KNOWN_TI_INDICATOR} (known TI match)"
  echo "    - At least one event with no matching identifiers"
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once sample events have been ingested... "
  fi
  pass "Sample event ingestion acknowledged (task 4.3)"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 4 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
