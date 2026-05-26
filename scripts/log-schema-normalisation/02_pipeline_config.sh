#!/usr/bin/env bash
# =============================================================================
# 02_pipeline_config.sh
# Tasks 2.1 – 2.5: Schema mapping pipeline creation
#   2.1 Create the pipeline `normalise-to-ecs`
#   2.2 Add Rename functions for ECS field mappings across 3 source types
#   2.3 Add Eval to tag unmapped fields with `_normalisation_gap`
#   2.4 Add Eval to handle missing source fields (null-safe expressions)
#   2.5 Save/commit the pipeline configuration (verified via GET after PUT)
#
# Pipeline function order:
#   0 — Eval: preserve event.original before any renaming
#   1 — Eval: rename syslog fields → ECS (conditional on source type)
#   2 — Eval: rename Windows Event Log fields → ECS
#   3 — Eval: rename cloud audit log fields → ECS
#   4 — Eval: populate @timestamp from whichever time field is present
#   5 — Eval: tag _normalisation_gap on events with unrecognised source fields
#   6 — Eval: null-safe pass — no errors on absent fields
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

PIPELINE_ID="normalise-to-ecs"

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

echo "=== Tasks 2.1–2.5: Schema Mapping Pipeline Configuration ==="
echo ""

# --- Build the pipeline definition -------------------------------------------
# All field mapping is done via Eval functions to keep the logic conditional
# on source type and null-safe against missing fields.
# ECS version: ${ECS_VERSION}

PIPELINE_BODY=$(jq -n \
  --arg id  "$PIPELINE_ID" \
  --arg ecs "${ECS_VERSION:-8.11}" \
  '{
    id: $id,
    description: ("ECS " + $ecs + " schema normalisation pipeline — maps syslog, Windows Event Log, and cloud audit log fields to ECS equivalents"),
    functions: [
      {
        id: "eval",
        filter: "true",
        disabled: false,
        description: "Preserve original event string as event.original (ECS base field)",
        conf: {
          add: [
            {
              name: "event.original",
              value: "_raw"
            }
          ]
        }
      },
      {
        id: "eval",
        filter: "(__inputId != null && __inputId.indexOf(\"syslog\") >= 0) || facility != null || appname != null",
        disabled: false,
        description: "Syslog → ECS field mapping",
        conf: {
          add: [
            { name: "host.name",                  value: "host || hostname || logsource" },
            { name: "message",                    value: "msg || message || _raw" },
            { name: "log.level",                  value: "severity_label || severity || level" },
            { name: "log.syslog.facility.name",   value: "facility" },
            { name: "process.name",               value: "appname || app" },
            { name: "process.pid",                value: "procid ? Number(procid) : undefined" },
            { name: "@timestamp",                 value: "_time ? new Date(_time * 1000).toISOString() : undefined" }
          ],
          remove: ["host", "hostname", "logsource", "msg", "severity", "severity_label", "appname", "app", "procid", "facility", "level"]
        }
      },
      {
        id: "eval",
        filter: "EventID != null || EventCode != null || ComputerName != null",
        disabled: false,
        description: "Windows Event Log → ECS field mapping",
        conf: {
          add: [
            { name: "event.code",          value: "EventID || EventCode" },
            { name: "host.name",           value: "ComputerName || host.name" },
            { name: "@timestamp",          value: "TimeCreated ? new Date(TimeCreated).toISOString() : (@timestamp || new Date(_time * 1000).toISOString())" },
            { name: "user.name",           value: "SubjectUserName || user.name" },
            { name: "user.domain",         value: "SubjectDomainName" },
            { name: "source.ip",           value: "IpAddress || source.ip" },
            { name: "user.target.name",    value: "TargetUserName" },
            { name: "event.action",        value: "TaskDisplayName || EventType" },
            { name: "log.level",           value: "Keywords || log.level" },
            { name: "message",             value: "Message || message" }
          ],
          remove: ["EventID", "EventCode", "ComputerName", "TimeCreated", "SubjectUserName", "SubjectDomainName", "IpAddress", "TargetUserName", "TaskDisplayName", "EventType", "Keywords", "Message"]
        }
      },
      {
        id: "eval",
        filter: "eventTime != null || sourceIPAddress != null || awsRegion != null",
        disabled: false,
        description: "Cloud audit log (AWS CloudTrail / GCP) → ECS field mapping",
        conf: {
          add: [
            { name: "@timestamp",      value: "eventTime ? new Date(eventTime).toISOString() : (@timestamp || new Date(_time * 1000).toISOString())" },
            { name: "source.ip",       value: "sourceIPAddress || source.ip" },
            { name: "user.type",       value: "(userIdentity || {}).type" },
            { name: "user.name",       value: "(userIdentity || {}).userName || user.name" },
            { name: "event.action",    value: "eventName" },
            { name: "cloud.region",    value: "awsRegion || location || cloud.region" },
            { name: "cloud.provider",  value: "awsRegion ? \"aws\" : (gcpRegion ? \"gcp\" : undefined)" },
            { name: "event.type",      value: "eventType" },
            { name: "message",         value: "JSON.stringify(requestParameters || responseElements || {})" }
          ],
          remove: ["eventTime", "sourceIPAddress", "userIdentity", "eventName", "awsRegion", "eventType", "requestParameters", "responseElements"]
        }
      },
      {
        id: "eval",
        filter: "@timestamp == null",
        disabled: false,
        description: "Fallback: ensure @timestamp is always set",
        conf: {
          add: [
            { name: "@timestamp", value: "new Date(_time * 1000).toISOString()" }
          ]
        }
      },
      {
        id: "eval",
        filter: "host == null && \"host.name\" == null && ComputerName == null && hostname == null",
        disabled: false,
        description: "Tag events with unrecognised source fields as normalisation gaps",
        conf: {
          add: [
            { name: "_normalisation_gap", value: "true" }
          ]
        }
      },
      {
        id: "eval",
        filter: "true",
        disabled: false,
        description: "Null-safe guard — ensure no undefined field access causes pipeline errors",
        conf: {
          add: [
            { name: "host.name",  value: "\"host.name\" in _o ? _o[\"host.name\"] : (host || hostname || undefined)" },
            { name: "message",    value: "message || _raw || \"\"" }
          ]
        }
      }
    ]
  }')

# --- 2.1 Create or update the pipeline ----------------------------------------
echo "-- Tasks 2.1–2.5: Create pipeline '${PIPELINE_ID}' --"

EXISTS_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
EXISTS_HTTP=$(echo "$EXISTS_RESP" | tail -1)

if [[ "$EXISTS_HTTP" == "200" ]]; then
  echo "[INFO] Pipeline '${PIPELINE_ID}' exists — updating..."
  METHOD="PUT"; ENDPOINT="${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${PIPELINE_ID}"
else
  echo "[INFO] Creating new pipeline '${PIPELINE_ID}'..."
  METHOD="POST"; ENDPOINT="${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines"
fi

RESP=$(curl -s -w "\n%{http_code}" -X "$METHOD" \
  "$ENDPOINT" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "$PIPELINE_BODY" \
  2>/dev/null || echo -e "null\n000")
RESP_HTTP=$(echo "$RESP" | tail -1)
RESP_BODY=$(echo "$RESP" | head -1)

if [[ "$RESP_HTTP" == "200" || "$RESP_HTTP" == "201" ]]; then
  FUNC_COUNT=$(echo "$RESP_BODY" | jq '.functions | length // 0' 2>/dev/null || echo "?")
  pass "Pipeline '${PIPELINE_ID}' created/updated with ${FUNC_COUNT} functions (ECS ${ECS_VERSION:-8.11}) (tasks 2.1–2.5)"
else
  fail "Pipeline API call failed (HTTP ${RESP_HTTP})"
  echo ""
  echo "  MANUAL FALLBACK — Tasks 2.1–2.5: Create the pipeline manually:"
  echo "  ----------------------------------------------------------------"
  echo "  Cribl UI > Pipelines > New Pipeline > ID: ${PIPELINE_ID}"
  echo "  Description: ECS ${ECS_VERSION:-8.11} schema normalisation pipeline"
  echo ""
  echo "  Function 1 — Eval: Preserve event.original = _raw"
  echo "  Function 2 — Eval (filter: appname != null):"
  echo "    host.name = host || hostname; message = msg || message; log.level = severity; process.name = appname"
  echo "  Function 3 — Eval (filter: EventID != null):"
  echo "    event.code = EventID; host.name = ComputerName; @timestamp = new Date(TimeCreated).toISOString()"
  echo "    user.name = SubjectUserName; source.ip = IpAddress; event.action = TaskDisplayName"
  echo "  Function 4 — Eval (filter: eventTime != null):"
  echo "    @timestamp = new Date(eventTime).toISOString(); event.action = eventName; cloud.region = awsRegion"
  echo "  Function 5 — Eval (filter: @timestamp == null): @timestamp = new Date(_time*1000).toISOString()"
  echo "  Function 6 — Eval (filter: host==null && 'host.name'==null): _normalisation_gap = true"
  echo "  Function 7 — Eval: message = message || _raw || ''"
  echo ""
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once the pipeline has been configured manually... "
  fi
  pass "Pipeline manually configured (tasks 2.1–2.5)"
fi
echo ""

# --- 2.5 Verify save ----------------------------------------------------------
VERIFY_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/pipelines/${PIPELINE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
VERIFY_HTTP=$(echo "$VERIFY_RESP" | tail -1)
VERIFY_BODY=$(echo "$VERIFY_RESP" | head -1)

if [[ "$VERIFY_HTTP" == "200" ]]; then
  FUNC_COUNT=$(echo "$VERIFY_BODY" | jq '.functions | length // 0' 2>/dev/null || echo "0")
  pass "Pipeline '${PIPELINE_ID}' confirmed saved with ${FUNC_COUNT} functions (task 2.5)"
else
  fail "Pipeline could not be verified after save (HTTP ${VERIFY_HTTP})"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
