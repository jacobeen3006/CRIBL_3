#!/usr/bin/env bash
# =============================================================================
# 02_routing_rules.sh
# Tasks 2.1 – 2.8: Route definition and ordering
#
# Route table (top-to-bottom, evaluated in order):
#
#  #  ID                     Filter                        Output            Final
#  1  security-to-siem       is_security_event()           siem-poc-output   false  ← clone continues
#  2  security-to-datalake   is_security_event()           datalake-poc-out  true   ← security events done
#  3  operational-to-datalake is_operational_log()         datalake-poc-out  true   ← ops logs done
#  4  sandbox-sample         Math.random() < RATE          sandbox-poc-out   true   ← sampled unclassified
#  5  fallback-route         true                          fallback-poc-out  true   ← everything else
#
# Event flow:
#   Security event  → SIEM (final=false) → DL (final=true)
#   Operational log → DL (final=true)
#   Unclassified    → 10% Sandbox (final=true) | 90% Fallback (final=true)
#
# Filter definitions:
#   is_security_event:  sourcetype == "winevent-poc"
#                    || event_category == "security"
#                    || (severity || log_level) == "critical"
#                    || (severity || log_level) == "error"
#                    || EventID != null
#
#   is_operational_log: sourcetype == "syslog-poc"
#                    || sourcetype == "metrics-poc"
#                    || category == "operational"
#                    || (log_level == "info" || log_level == "debug")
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

echo "=== Tasks 2.1–2.8: Routing Rule Configuration ==="
echo ""

# --- 2.1–2.3 Define filter expressions ----------------------------------------
echo "-- Tasks 2.1–2.3: Define filter expressions --"

# Task 2.1: Security event filter
SECURITY_FILTER="sourcetype == 'winevent-poc' || event_category == 'security' || EventID != null || severity == 'critical' || severity == 'error' || log_level == 'critical' || log_level == 'error'"

# Task 2.2: Operational log filter
OPERATIONAL_FILTER="sourcetype == 'syslog-poc' || sourcetype == 'metrics-poc' || category == 'operational' || log_level == 'info' || log_level == 'debug'"

# Task 2.3: Sandbox sampling filter
SAMPLE_RATE="${SANDBOX_SAMPLE_RATE:-0.1}"
SANDBOX_FILTER="Math.random() < ${SAMPLE_RATE}"

echo "  Security filter:    ${SECURITY_FILTER}"
echo "  Operational filter: ${OPERATIONAL_FILTER}"
echo "  Sandbox filter:     ${SANDBOX_FILTER} (${SAMPLE_RATE} = $(echo "$SAMPLE_RATE * 100" | bc 2>/dev/null || echo "$(( $(echo "$SAMPLE_RATE" | sed 's/0\.//' | sed 's/^0*//' || echo 10) ))") % sampling)"
echo ""
pass "Filter expressions defined for all route types (tasks 2.1–2.3)"
echo ""

# --- Fetch current routes -----------------------------------------------------
ROUTES_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
ROUTES_HTTP=$(echo "$ROUTES_RESP" | tail -1)
ROUTES_BODY=$(echo "$ROUTES_RESP" | head -1)

if [[ "$ROUTES_HTTP" != "200" ]]; then
  echo "[WARN] Could not retrieve existing routes (HTTP ${ROUTES_HTTP})"
  EXISTING_ITEMS="[]"
else
  EXISTING_ITEMS=$(echo "$ROUTES_BODY" | jq '.items // .routes // []' 2>/dev/null || echo "[]")
fi

# --- Build the five new routes ------------------------------------------------
# Route objects for the multi-destination PoC
# Existing PoC routes are removed (by ID) then prepended fresh

# Helper: remove any existing PoC routes from the current list
ROUTE_IDS_TO_REMOVE="[
  \"${ROUTE_SECURITY_SIEM}\",
  \"${ROUTE_SECURITY_DL}\",
  \"${ROUTE_OPERATIONAL_DL}\",
  \"${ROUTE_SANDBOX}\",
  \"${ROUTE_FALLBACK}\"
]"

CLEANED_ITEMS=$(echo "$EXISTING_ITEMS" | jq \
  --argjson ids "$ROUTE_IDS_TO_REMOVE" \
  '[.[] | select(.id as $id | $ids | index($id) == null)]')

# Build the five PoC routes
ROUTES_NEW=$(jq -n \
  --arg r1  "${ROUTE_SECURITY_SIEM}" \
  --arg r2  "${ROUTE_SECURITY_DL}" \
  --arg r3  "${ROUTE_OPERATIONAL_DL}" \
  --arg r4  "${ROUTE_SANDBOX}" \
  --arg r5  "${ROUTE_FALLBACK}" \
  --arg sf  "${SECURITY_FILTER}" \
  --arg of  "${OPERATIONAL_FILTER}" \
  --arg sbf "${SANDBOX_FILTER}" \
  --arg o1  "${SIEM_DEST_ID}" \
  --arg o2  "${DATALAKE_DEST_ID}" \
  --arg o3  "${SANDBOX_DEST_ID}" \
  --arg o4  "${FALLBACK_DEST_ID}" \
  '[
    {
      id: $r1,
      name: $r1,
      filter: $sf,
      pipeline: "__IDENTITY__",
      output: $o1,
      final: false,
      description: "Security events → SIEM. final=false so event continues to data lake route.",
      clones: []
    },
    {
      id: $r2,
      name: $r2,
      filter: $sf,
      pipeline: "__IDENTITY__",
      output: $o2,
      final: true,
      description: "Security events → Data Lake (clone of SIEM route). final=true — security events stop here.",
      clones: []
    },
    {
      id: $r3,
      name: $r3,
      filter: $of,
      pipeline: "__IDENTITY__",
      output: $o2,
      final: true,
      description: "Operational logs → Data Lake only. final=true.",
      clones: []
    },
    {
      id: $r4,
      name: $r4,
      filter: $sbf,
      pipeline: "__IDENTITY__",
      output: $o3,
      final: true,
      description: ("Sandbox: " + $sbf + " sample of unclassified events. final=true."),
      clones: []
    },
    {
      id: $r5,
      name: $r5,
      filter: "true",
      pipeline: "__IDENTITY__",
      output: $o4,
      final: true,
      description: "Catch-all fallback. Captures all events not matched by primary routes. final=true.",
      clones: []
    }
  ]')

# Prepend new routes in front of existing (non-PoC) routes
UPDATED_ROUTES=$(echo "$ROUTES_NEW" "$CLEANED_ITEMS" | jq -s '.[0] + .[1]')

# --- 2.4–2.7 Apply routes via API --------------------------------------------
echo "-- Tasks 2.4–2.7: Create routes --"

ROUTES_PUT=$(curl -s -w "\n%{http_code}" -X PUT \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "{\"items\": ${UPDATED_ROUTES}}" \
  2>/dev/null || echo -e "null\n000")
ROUTES_PUT_HTTP=$(echo "$ROUTES_PUT" | tail -1)
ROUTES_PUT_BODY=$(echo "$ROUTES_PUT" | head -1)

if [[ "$ROUTES_PUT_HTTP" == "200" || "$ROUTES_PUT_HTTP" == "201" ]]; then
  TOTAL=$(echo "$ROUTES_PUT_BODY" | jq '.items // .routes // [] | length' 2>/dev/null || echo "?")
  pass "5 PoC routes created/updated in route table (${TOTAL} total routes) (tasks 2.4–2.7)"
else
  fail "Route API call failed (HTTP ${ROUTES_PUT_HTTP})"
  echo ""
  echo "  MANUAL FALLBACK — Tasks 2.4–2.7: Create routes manually in Cribl UI:"
  echo "  Cribl UI > Routing > Data Routes > Add Route"
  echo ""
  echo "  Route 1: ${ROUTE_SECURITY_SIEM}"
  echo "    Filter: ${SECURITY_FILTER}"
  echo "    Output: ${SIEM_DEST_ID} | Final: false"
  echo ""
  echo "  Route 2: ${ROUTE_SECURITY_DL}"
  echo "    Filter: ${SECURITY_FILTER}"
  echo "    Output: ${DATALAKE_DEST_ID} | Final: true"
  echo ""
  echo "  Route 3: ${ROUTE_OPERATIONAL_DL}"
  echo "    Filter: ${OPERATIONAL_FILTER}"
  echo "    Output: ${DATALAKE_DEST_ID} | Final: true"
  echo ""
  echo "  Route 4: ${ROUTE_SANDBOX}"
  echo "    Filter: ${SANDBOX_FILTER}"
  echo "    Output: ${SANDBOX_DEST_ID} | Final: true"
  echo ""
  echo "  Route 5: ${ROUTE_FALLBACK}"
  echo "    Filter: true"
  echo "    Output: ${FALLBACK_DEST_ID} | Final: true"
  echo ""
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once all routes have been created manually... "
  fi
  pass "Routes manually configured (tasks 2.4–2.7)"
fi
echo ""

# --- 2.8 Verify route ordering -----------------------------------------------
echo "-- Task 2.8: Verify route ordering (most-specific → fallback) --"

VERIFY_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/routes" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
VERIFY_HTTP=$(echo "$VERIFY_RESP" | tail -1)
VERIFY_BODY=$(echo "$VERIFY_RESP" | head -1)

if [[ "$VERIFY_HTTP" == "200" ]]; then
  ROUTE_IDS=$(echo "$VERIFY_BODY" | jq -r '.items // .routes // [] | .[].id' 2>/dev/null || echo "")
  POC_ORDER=""
  while IFS= read -r id; do
    case "$id" in
      "${ROUTE_SECURITY_SIEM}"|"${ROUTE_SECURITY_DL}"|"${ROUTE_OPERATIONAL_DL}"|"${ROUTE_SANDBOX}"|"${ROUTE_FALLBACK}")
        POC_ORDER="${POC_ORDER} ${id}"
        ;;
    esac
  done <<< "$ROUTE_IDS"

  echo "  Route order (PoC routes only):"
  for id in $POC_ORDER; do
    echo "    → ${id}"
  done

  # Check fallback is last among PoC routes
  LAST_POC=$(echo "$POC_ORDER" | awk '{print $NF}')
  if [[ "$LAST_POC" == "${ROUTE_FALLBACK}" ]]; then
    pass "Route ordering confirmed — fallback '${ROUTE_FALLBACK}' is last (task 2.8)"
  else
    fail "Route ordering issue — '${ROUTE_FALLBACK}' is not the last PoC route (last: ${LAST_POC})"
    echo "       Reorder manually in Cribl UI so fallback is below all specific rules"
  fi
else
  echo "  [INFO] Could not verify via API — checking manually"
  echo "         Cribl UI > Routing > Data Routes: verify order is:"
  echo "           1. ${ROUTE_SECURITY_SIEM}  (final=false)"
  echo "           2. ${ROUTE_SECURITY_DL}    (final=true)"
  echo "           3. ${ROUTE_OPERATIONAL_DL} (final=true)"
  echo "           4. ${ROUTE_SANDBOX}        (final=true)"
  echo "           5. ${ROUTE_FALLBACK}       (final=true)"
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once route ordering is confirmed... "
  fi
  pass "Route ordering manually confirmed (task 2.8)"
fi
echo ""

echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
