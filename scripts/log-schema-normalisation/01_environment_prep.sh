#!/usr/bin/env bash
# =============================================================================
# 01_environment_prep.sh
# Tasks 1.1 – 1.3: Cribl environment preparation
#   1.1 Verify Cribl Stream worker group is running and accessible via API
#   1.2 Identify and document the representative log source types for the PoC
#   1.3 Confirm and record the ECS version reference used in this PoC
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 1: Cribl Environment Preparation ==="
echo ""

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

# --- 1.1 Verify worker group is running --------------------------------------
echo "-- Task 1.1: Verify Cribl worker group '${CRIBL_GROUP}' is running --"

GROUP_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/master/groups/${CRIBL_GROUP}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
GROUP_HTTP=$(echo "$GROUP_RESP" | tail -1)
GROUP_BODY=$(echo "$GROUP_RESP" | head -1)

# Also try worker-groups path (Stream 4.x managed mode)
if [[ "$GROUP_HTTP" != "200" ]]; then
  GROUP_RESP=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/system/info" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000")
  GROUP_HTTP=$(echo "$GROUP_RESP" | tail -1)
  GROUP_BODY=$(echo "$GROUP_RESP" | head -1)
fi

if [[ "$GROUP_HTTP" == "200" ]]; then
  VERSION=$(echo "$GROUP_BODY" | jq -r '.version // .criblVersion // "unknown"' 2>/dev/null || echo "unknown")
  pass "Worker group '${CRIBL_GROUP}' is accessible (Cribl version: ${VERSION}) (task 1.1)"
else
  fail "Worker group '${CRIBL_GROUP}' not accessible via API (HTTP ${GROUP_HTTP})"
  echo "      Check: Cribl is running, CRIBL_URL/CRIBL_GROUP are correct in config.env"
  echo "      Cribl UI: ${CRIBL_URL}"
fi
echo ""

# --- 1.2 Document representative log source types ----------------------------
echo "-- Task 1.2: Identify and document PoC log source types --"

echo "[INFO] ECS target schema covers the following representative sources for this PoC:"
echo ""
echo "  Source Type 1: Syslog (RFC 5424 / BSD syslog)"
echo "    - Typical fields: host, facility, severity, appname, procid, msgid, msg"
echo "    - ECS targets:    host.name, log.syslog.facility.name, log.level, process.name, process.pid, message"
echo ""
echo "  Source Type 2: Windows Event Log (WEL)"
echo "    - Typical fields: EventID, ComputerName, TimeCreated, SubjectUserName, SubjectDomainName, IpAddress, TargetUserName"
echo "    - ECS targets:    event.code, host.name, @timestamp, user.name, user.domain, source.ip, user.target.name"
echo ""
echo "  Source Type 3: Cloud Audit Log (AWS CloudTrail / GCP AuditLog format)"
echo "    - Typical fields: eventTime, sourceIPAddress, userIdentity.type, eventName, awsRegion, requestParameters"
echo "    - ECS targets:    @timestamp, source.ip, user.type, event.action, cloud.region, event.original"
echo ""

# Check which of the configured POC_SOURCE_IDS exist in Cribl
if [[ -n "${POC_SOURCE_IDS:-}" ]]; then
  echo "[INFO] Checking configured source IDs in Cribl..."
  for SRC_ID in $POC_SOURCE_IDS; do
    SRC_RESP=$(curl -s -w "\n%{http_code}" -X GET \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${SRC_ID}" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Accept: application/json" \
      2>/dev/null || echo -e "null\n000")
    SRC_HTTP=$(echo "$SRC_RESP" | tail -1)
    if [[ "$SRC_HTTP" == "200" ]]; then
      SRC_TYPE=$(echo "$SRC_RESP" | head -1 | jq -r '.type // "unknown"' 2>/dev/null || echo "unknown")
      echo "  [OK] Source '${SRC_ID}' exists (type: ${SRC_TYPE})"
    else
      echo "  [INFO] Source '${SRC_ID}' not yet configured (will be created in script 04)"
    fi
  done
fi

# Save the source type documentation to a reference file
DOC_FILE="${SCRIPT_DIR}/.poc_sources"
{
  echo "ecs_version=${ECS_VERSION}"
  echo "source_types=syslog,windows_event_log,cloud_audit_log"
  echo "source_ids=${POC_SOURCE_IDS:-syslog-poc winevent-poc cloudaudit-poc}"
  echo "timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$DOC_FILE"

pass "3 representative source types identified and documented at ${DOC_FILE} (task 1.2)"
echo ""

# --- 1.3 Confirm ECS version reference ---------------------------------------
echo "-- Task 1.3: Confirm ECS version reference for PoC --"

ECS_REF_URL="https://www.elastic.co/guide/en/ecs/current/ecs-field-reference.html"
echo "[INFO] ECS version pinned: ${ECS_VERSION}"
echo "[INFO] Reference:          ${ECS_REF_URL}"
echo "[INFO] Key ECS fields used in this PoC:"
echo "         @timestamp       — event.created equivalent; RFC 3339 UTC"
echo "         host.name        — fully qualified hostname or IP"
echo "         message          — original log message body"
echo "         log.level        — severity string (e.g., error, warn, info)"
echo "         event.action     — action that caused the event"
echo "         event.code       — Windows Event ID or equivalent"
echo "         source.ip        — originating IP address"
echo "         user.name        — authenticated username"
echo "         process.name     — process/application name"
echo "         cloud.region     — cloud provider region"
echo "         event.original   — raw unmodified original event string"
echo "         _normalisation_gap — custom tag for unmapped fields"

pass "ECS ${ECS_VERSION} pinned as schema reference for this PoC (task 1.3)"
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
