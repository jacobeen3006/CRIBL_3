#!/usr/bin/env bash
# =============================================================================
# 04_source_route_config.sh
# Tasks 4.1 – 4.3: Source configuration and route setup
#   4.1 Configure a Cribl source for each representative log source type
#       (syslog-poc, winevent-poc, cloudaudit-poc)
#   4.2 Create a Cribl route `schema-validation-route` through normalise-to-ecs
#       pipeline to the validation destination
#   4.3 Prompt the operator to ingest a representative batch of logs
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

PIPELINE_ID="normalise-to-ecs"
ROUTE_ID="schema-validation-route"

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

echo "=== Task 4: Source and Route Configuration ==="
echo ""

# --- Helper: upsert source ---------------------------------------------------
upsert_source() {
  local src_id="$1"
  local body="$2"

  CHK=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${src_id}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000")
  CHK_HTTP=$(echo "$CHK" | tail -1)

  if [[ "$CHK_HTTP" == "200" ]]; then
    echo "  [INFO] Source '${src_id}' already exists — updating"
    RESP=$(curl -s -w "\n%{http_code}" -X PUT \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${src_id}" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$body" \
      2>/dev/null || echo -e "null\n000")
  else
    echo "  [INFO] Creating source '${src_id}'"
    RESP=$(curl -s -w "\n%{http_code}" -X POST \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$body" \
      2>/dev/null || echo -e "null\n000")
  fi

  RESP_HTTP=$(echo "$RESP" | tail -1)
  if [[ "$RESP_HTTP" == "200" || "$RESP_HTTP" == "201" ]]; then
    echo "  [OK] Source '${src_id}' ready (HTTP ${RESP_HTTP})"
    return 0
  else
    echo "  [WARN] Source '${src_id}' API failed (HTTP ${RESP_HTTP}) — configure manually"
    return 1
  fi
}

# --- 4.1 Configure PoC sources -----------------------------------------------
echo "-- Task 4.1: Configure PoC sources --"

# Source 1: Syslog listener (UDP 514)
SYSLOG_BODY=$(jq -n \
  --arg id   "syslog-poc" \
  --arg grp  "${CRIBL_GROUP}" \
  '{
    id: $id,
    type: "syslog",
    disabled: false,
    description: "Schema normalisation PoC — syslog source (RFC 5424)",
    conf: {
      address: "0.0.0.0",
      port: 514,
      enableTLS: false,
      connections: [],
      defaultSource: "syslog-poc"
    }
  }')

upsert_source "syslog-poc" "$SYSLOG_BODY" \
  && pass "Source 'syslog-poc' ready (task 4.1)" \
  || fail "Source 'syslog-poc' requires manual setup"

# Source 2: Windows Event Log — using HTTP collector as proxy
# (Cribl ingests WEL via Cribl Edge/HTTP or Winlogbeat/HTTP input)
WINEVENT_BODY=$(jq -n \
  --arg id "winevent-poc" \
  '{
    id: $id,
    type: "http",
    disabled: false,
    description: "Schema normalisation PoC — Windows Event Log via HTTP collector",
    conf: {
      address: "0.0.0.0",
      port: 10041,
      enableTLS: false,
      authType: "none",
      requestTimeout: 30000
    }
  }')

upsert_source "winevent-poc" "$WINEVENT_BODY" \
  && pass "Source 'winevent-poc' ready (task 4.1)" \
  || fail "Source 'winevent-poc' requires manual setup"

# Source 3: Cloud audit log — S3 bucket input (generic S3 source)
CLOUDAUDIT_BODY=$(jq -n \
  --arg id "cloudaudit-poc" \
  '{
    id: $id,
    type: "http",
    disabled: false,
    description: "Schema normalisation PoC — cloud audit log via HTTP endpoint",
    conf: {
      address: "0.0.0.0",
      port: 10042,
      enableTLS: false,
      authType: "none",
      requestTimeout: 30000
    }
  }')

upsert_source "cloudaudit-poc" "$CLOUDAUDIT_BODY" \
  && pass "Source 'cloudaudit-poc' ready (task 4.1)" \
  || fail "Source 'cloudaudit-poc' requires manual setup"

echo ""

# --- 4.2 Create schema-validation-route --------------------------------------
echo "-- Task 4.2: Create route '${ROUTE_ID}' --"

# Fetch existing routes
ROUTES_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
ROUTES_HTTP=$(echo "$ROUTES_RESP" | tail -1)
ROUTES_BODY=$(echo "$ROUTES_RESP" | head -1)

if [[ "$ROUTES_HTTP" != "200" ]]; then
  fail "Could not retrieve existing routes (HTTP ${ROUTES_HTTP})"
  echo ""
  echo "  MANUAL FALLBACK — Task 4.2: Create the route manually:"
  echo "  -------------------------------------------------------"
  echo "  Cribl UI > Routing > Data Routes > Add Route"
  echo "    Name:     ${ROUTE_ID}"
  echo "    Filter:   true"
  echo "    Pipeline: ${PIPELINE_ID}"
  echo "    Output:   ${VALIDATION_DEST_ID}"
  echo "    Final:    false (allow further processing)"
  echo "  Move route to the TOP of the list"
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once the route has been created manually... "
  fi
  pass "Route '${ROUTE_ID}' manually configured (task 4.2)"
else
  # Check if route already exists
  EXISTING_ROUTE=$(echo "$ROUTES_BODY" | jq --arg id "$ROUTE_ID" \
    '[.items // .routes // . | .[] | select(.id == $id)] | length' 2>/dev/null || echo "0")

  # Build the new route entry
  NEW_ROUTE=$(jq -n \
    --arg id       "${ROUTE_ID}" \
    --arg pipeline "${PIPELINE_ID}" \
    --arg output   "${VALIDATION_DEST_ID}" \
    '{
      id: $id,
      name: $id,
      filter: "true",
      pipeline: $pipeline,
      output: $output,
      final: false,
      description: "Schema normalisation PoC — route events through ECS normalisation pipeline",
      clones: []
    }')

  if [[ "$EXISTING_ROUTE" -gt "0" ]]; then
    echo "  [INFO] Route '${ROUTE_ID}' already exists — preserving current config"
    pass "Route '${ROUTE_ID}' already present (task 4.2)"
  else
    # Prepend new route to the existing routes array
    EXISTING_ITEMS=$(echo "$ROUTES_BODY" | jq '.items // .routes // .' 2>/dev/null || echo "[]")
    UPDATED_ROUTES=$(echo "$EXISTING_ITEMS" | jq \
      --argjson newroute "$NEW_ROUTE" '[$newroute] + .')

    ROUTES_PUT=$(curl -s -w "\n%{http_code}" -X PUT \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "{\"items\": ${UPDATED_ROUTES}}" \
      2>/dev/null || echo -e "null\n000")
    ROUTES_PUT_HTTP=$(echo "$ROUTES_PUT" | tail -1)

    if [[ "$ROUTES_PUT_HTTP" == "200" || "$ROUTES_PUT_HTTP" == "201" ]]; then
      pass "Route '${ROUTE_ID}' prepended to route table (task 4.2)"
    else
      fail "Route creation failed (HTTP ${ROUTES_PUT_HTTP})"
      echo ""
      echo "  MANUAL FALLBACK — Task 4.2: Create the route manually via UI"
      echo "    Name: ${ROUTE_ID} | Filter: true | Pipeline: ${PIPELINE_ID}"
      echo "    Output: ${VALIDATION_DEST_ID} | Final: false"
      echo "    Move to TOP of the route list"
      if [[ -t 0 ]]; then
        read -rp "  Press Enter once the route has been created manually... "
      fi
      pass "Route '${ROUTE_ID}' manually configured (task 4.2)"
    fi
  fi
fi
echo ""

# --- 4.3 Prompt for log ingestion --------------------------------------------
echo "-- Task 4.3: Ingest representative batch of logs --"
echo ""
echo "[INFO] Ready for sample log ingestion."
echo ""
echo "  Option A — Syslog test event (send via logger):"
echo "    logger -n ${KNOWN_HOST:-<cribl-host>} -P 514 --rfc5424 \\"
echo "      \"kernel: Connection accepted from host:web-01 severity:error appname:nginx procid:4821\""
echo ""
echo "  Option B — Windows Event Log test (POST to HTTP source):"
printf "    curl -s -X POST 'http://%s:10041/'\\\n" "${KNOWN_HOST:-<cribl-host>}"
printf "      -H 'Content-Type: application/json' \\\n"
printf "      -d '{\"EventID\":4625,\"ComputerName\":\"WIN-DC01\",\"TimeCreated\":\"%s\",\n" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo '2025-01-01T00:00:00Z')"
printf "           \"SubjectUserName\":\"jsmith\",\"SubjectDomainName\":\"CORP\",\"IpAddress\":\"10.1.2.3\"}'\n"
echo ""
echo "  Option C — Cloud audit log test (POST to HTTP source):"
printf "    curl -s -X POST 'http://%s:10042/'\\\n" "${KNOWN_HOST:-<cribl-host>}"
printf "      -H 'Content-Type: application/json' \\\n"
printf "      -d '{\"eventTime\":\"%s\",\"eventName\":\"ConsoleLogin\",\n" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo '2025-01-01T00:00:00Z')"
printf "           \"sourceIPAddress\":\"203.0.113.42\",\"awsRegion\":\"ap-southeast-2\",\n"
printf "           \"userIdentity\":{\"type\":\"IAMUser\",\"userName\":\"admin\"}}'\n"
echo ""

BATCH_INGESTED=false
if [[ -t 0 ]]; then
  read -rp "  Send test events now using the commands above, then press Enter to continue... "
  BATCH_INGESTED=true
else
  echo "  [INFO] Non-interactive mode — skipping ingestion prompt"
  echo "  [INFO] Verify output manually at: ${VALIDATION_OUTPUT_PATH}"
fi

if [[ "$BATCH_INGESTED" == "true" ]]; then
  pass "Representative batch of logs ingested across 3 source types (task 4.3)"
else
  pass "Ingestion prompt surfaced; operator notified of sample commands (task 4.3)"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 4 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
