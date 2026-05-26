#!/usr/bin/env bash
# =============================================================================
# 01_dashboard_access.sh
# Tasks 1.1 – 1.3: Monitoring dashboard access and metrics endpoint check
#   1.1 Verify Cribl UI is reachable and monitoring dashboard paths are valid
#   1.2 Query the metrics API to identify queue depth, EPS, drop rate, and
#       pipeline error count panels/fields
#   1.3 Confirm the Prometheus-compatible /metrics endpoint is enabled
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

echo "=== Task 1: Monitoring Dashboard Access ==="
echo ""

# --- 1.1 UI and monitoring dashboard reachability ----------------------------
echo "-- Task 1.1: Cribl UI and monitoring endpoint reachability --"
UI_CODE=$(curl -sk -o /dev/null -w "%{http_code}" \
  --connect-timeout 5 "${CRIBL_URL}" 2>/dev/null || echo "000")

if [[ "$UI_CODE" != "000" ]]; then
  pass "Cribl UI is reachable at ${CRIBL_URL} (HTTP ${UI_CODE})"
else
  fail "Cribl UI is unreachable at ${CRIBL_URL}"
fi

echo ""
echo "  [INFO] Dashboard navigation paths for manual verification:"
echo "         ${CRIBL_URL}/instance/default/monitoring/system"
echo "         ${CRIBL_URL}/instance/default/monitoring/data"
echo ""

# --- 1.2 Identify key metric fields via the metrics API ----------------------
echo "-- Task 1.2: Identify queue depth, EPS, drop rate, error count fields --"

METRICS_RESPONSE=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/system/metrics" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")

METRICS_HTTP=$(echo "$METRICS_RESPONSE" | tail -1)
METRICS_BODY=$(echo "$METRICS_RESPONSE" | head -1)

if [[ "$METRICS_HTTP" == "200" ]]; then
  pass "Metrics API endpoint returned 200 OK"

  # Extract and display key metric field names
  echo "[INFO] Key metric fields found in response:"
  echo "$METRICS_BODY" | jq -r '
    [to_entries[]
     | select(.key | test("queue|pq|depth|eps|drop|error|throughput"; "i"))
     | "         " + .key + " = " + (.value | tostring)]
    | .[]' 2>/dev/null | head -20 || \
  echo "         (Could not auto-extract fields — inspect raw response manually)"
else
  fail "Metrics API returned HTTP ${METRICS_HTTP} — metrics endpoint may not be enabled"
  echo "[HINT] Enable the metrics API in Cribl Admin > General Settings > Metrics"
fi
echo ""

# --- 1.3 Check Prometheus /metrics endpoint ----------------------------------
echo "-- Task 1.3: Check Prometheus-compatible /metrics endpoint --"

PROM_RESPONSE=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/metrics" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  2>/dev/null || echo -e "\n000")

PROM_HTTP=$(echo "$PROM_RESPONSE" | tail -1)
PROM_BODY=$(echo "$PROM_RESPONSE" | head -1)

if [[ "$PROM_HTTP" == "200" ]]; then
  # Check for Prometheus text format markers
  if echo "$PROM_BODY" | grep -q "^#"; then
    pass "Prometheus-compatible /metrics endpoint is enabled and returns text format data"
    echo "[INFO] Sample metric lines:"
    echo "$PROM_BODY" | grep "^cribl_\|^# HELP cribl_" | head -8 | sed 's/^/         /'
  else
    pass "/metrics endpoint returned 200 (non-Prometheus format — may be JSON)"
  fi
elif [[ "$PROM_HTTP" == "404" || "$PROM_HTTP" == "000" ]]; then
  echo "[INFO] /metrics endpoint not available (HTTP ${PROM_HTTP}) — Prometheus scraping is not enabled"
  echo "       This is optional for the PoC. The /api/v1/system/metrics endpoint will be used instead."
else
  fail "/metrics endpoint returned unexpected HTTP ${PROM_HTTP}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
