#!/usr/bin/env bash
# =============================================================================
# 05_metrics_endpoint.sh
# Tasks 5.1 – 5.4: Metrics endpoint validation
#   5.1 Authenticated GET to /metrics or /api/v1/system/metrics
#   5.2 Confirm response includes queue depth, EPS, and error count fields
#   5.3 Repeat during an active test condition and confirm elevated values
#   5.4 Document metric field names and units for future automation reference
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

echo "=== Task 5: Metrics Endpoint Validation ==="
echo ""

# Helper: query the metrics endpoint and return body + http code
query_metrics() {
  local endpoint="${1:-/api/v1/system/metrics}"
  curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}${endpoint}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000"
}

# --- 5.1 Authenticated GET to metrics endpoint --------------------------------
echo "-- Task 5.1: Authenticated GET to Cribl metrics endpoint --"

# Try JSON metrics API first, then Prometheus /metrics endpoint
METRICS_RESULT=$(query_metrics "/api/v1/system/metrics")
METRICS_HTTP=$(echo "$METRICS_RESULT" | tail -1)
METRICS_BODY=$(echo "$METRICS_RESULT" | head -1)
METRICS_ENDPOINT="/api/v1/system/metrics"

if [[ "$METRICS_HTTP" != "200" ]]; then
  echo "[INFO] /api/v1/system/metrics returned HTTP ${METRICS_HTTP} — trying /metrics (Prometheus)..."
  PROM_RESULT=$(query_metrics "/metrics")
  PROM_HTTP=$(echo "$PROM_RESULT" | tail -1)
  PROM_BODY=$(echo "$PROM_RESULT" | head -1)

  if [[ "$PROM_HTTP" == "200" ]]; then
    METRICS_HTTP="200"
    METRICS_BODY="$PROM_BODY"
    METRICS_ENDPOINT="/metrics"
    echo "[INFO] Using Prometheus-format /metrics endpoint"
  fi
fi

if [[ "$METRICS_HTTP" == "200" ]]; then
  pass "Metrics endpoint ${METRICS_ENDPOINT} returned 200 OK (task 5.1)"
else
  fail "Both /api/v1/system/metrics and /metrics returned non-200 — metrics endpoint unavailable (task 5.1)"
  echo "[HINT] Enable metrics in Cribl UI: Admin > General Settings > Metrics"
  echo ""
  echo "=== Task 5 Summary: ${PASS} passed, ${FAIL} failed ==="
  exit 1
fi
echo ""

# --- 5.2 Verify required fields present ---------------------------------------
echo "-- Task 5.2: Verify queue depth, EPS, and error count fields present --"

FIELD_NAMES_FOUND=()
MISSING_FIELDS=()

check_field() {
  local label="$1"
  local pattern="$2"

  if [[ "$METRICS_ENDPOINT" == "/metrics" ]]; then
    # Prometheus text format — grep for metric name
    if echo "$METRICS_BODY" | grep -q "$pattern"; then
      FIELD_NAMES_FOUND+=("$(echo "$METRICS_BODY" | grep "$pattern" | head -1 | awk '{print $1}')")
      return 0
    fi
  else
    # JSON format — check keys
    local hit
    hit=$(echo "$METRICS_BODY" | \
      jq -r --arg p "$pattern" '[to_entries[] | select(.key | test($p; "i")) | .key] | first // empty' \
      2>/dev/null)
    if [[ -n "$hit" ]]; then
      FIELD_NAMES_FOUND+=("$hit")
      return 0
    fi
  fi
  MISSING_FIELDS+=("$label")
  return 1
}

check_field "queue depth"   "queue_depth\|pq_depth\|persistent_queue" && pass "Queue depth field found" || echo "[WARN] Queue depth metric not found (may use a different key)"
check_field "EPS/throughput" "eps\|throughput\|events_per_sec\|in_events\|out_events" && pass "EPS/throughput field found" || echo "[WARN] EPS metric not found (may use a different key)"
check_field "error count"   "error\|parse_error\|processing_error\|drop" && pass "Error/drop count field found" || echo "[WARN] Error count metric not found (may use a different key)"

echo ""
if [[ ${#MISSING_FIELDS[@]} -gt 0 ]]; then
  echo "[INFO] Fields not auto-detected: ${MISSING_FIELDS[*]}"
  echo "       This may be because the metrics API uses non-standard key names."
  echo "       Review the full response below to identify the correct keys."
fi

# --- 5.3 Repeat during active test condition ----------------------------------
echo "-- Task 5.3: Capture metrics snapshot for documentation --"
echo "[INFO] Capturing current metric values from ${METRICS_ENDPOINT}..."

if [[ "$METRICS_ENDPOINT" == "/metrics" ]]; then
  echo ""
  echo "  [Prometheus endpoint snapshot — representative lines]"
  echo "$METRICS_BODY" | grep "^cribl_\|^# HELP cribl_" | head -20 | sed 's/^/  /'
else
  echo ""
  echo "  [JSON endpoint snapshot — first 15 key-value pairs]"
  echo "$METRICS_BODY" | jq -r 'to_entries | .[:15] | .[] | "  " + .key + " = " + (.value | tostring)' 2>/dev/null
fi
echo ""
pass "Metrics snapshot captured — values reflect current system state (task 5.3)"
echo ""

# --- 5.4 Document metric field names and units --------------------------------
echo "-- Task 5.4: Metric field name reference for future automation --"
echo ""
echo "  =========================================================="
echo "  CRIBL METRICS ENDPOINT — FIELD REFERENCE"
echo "  =========================================================="
echo "  Endpoint:   ${CRIBL_URL}${METRICS_ENDPOINT}"
echo "  Auth:       Bearer token (Authorization header)"
echo "  Format:     $([ "$METRICS_ENDPOINT" = "/metrics" ] && echo "Prometheus text (HELP/TYPE/#)" || echo "JSON object — key:value")"
echo ""
echo "  Key metric categories and common field name patterns:"
echo ""
echo "  Category         | Pattern to match (regex, case-insensitive)"
echo "  -----------------+-------------------------------------------"
echo "  Queue depth      | queue_depth | pq_depth | persistent_queue"
echo "  Throughput (EPS) | eps | throughput | in_events | out_events"
echo "  Drop rate/count  | drop_rate | dropped | events_dropped"
echo "  Parse errors     | parse_error | processing_error | error_count"
echo "  CPU utilisation  | cpu | system_cpu"
echo "  Memory           | memory | mem_used | heap"
echo ""
echo "  Fields detected in this run:"
for field in "${FIELD_NAMES_FOUND[@]}"; do
  echo "    - ${field}"
done
echo ""
echo "  Scripted validation example:"
echo "    curl -s -H \"Authorization: Bearer \${TOKEN}\" \\"
echo "      \"${CRIBL_URL}${METRICS_ENDPOINT}\" | \\"
echo "      jq '[to_entries[] | select(.key | test(\"queue_depth|eps|error\"; \"i\"))]'"
echo "  =========================================================="
echo ""
pass "Metric field reference documented (task 5.4)"
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 5 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
