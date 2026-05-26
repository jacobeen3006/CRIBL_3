#!/usr/bin/env bash
# =============================================================================
# 02_replay_source_config.sh
# Tasks 2.1 – 2.4: Replay source configuration
#   2.1 Create a Cribl Collector source named 'historical-log-replay'
#   2.2 Configure the storage path and time-range key prefix filter
#   2.3 Set the events-per-second rate limit on the replay source
#   2.4 Configure the source to apply the appropriate processing pipeline
#
# The source ID 'historical-log-replay' is saved for use by scripts 04 and 05.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

SOURCE_ID="historical-log-replay"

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

echo "=== Task 2: Replay Source Configuration ==="
echo ""

# --- Build source body based on storage type ---------------------------------
build_source_body() {
  local source_id="$1"
  local eps_limit="$2"
  local pipeline="$3"

  case "$STORAGE_TYPE" in
    s3)
      # Build S3 credentials section
      local s3_auth="{}"
      if [[ -n "${AWS_ACCESS_KEY_ID:-}" && -n "${AWS_SECRET_ACCESS_KEY:-}" ]]; then
        s3_auth=$(jq -n \
          --arg kid "$AWS_ACCESS_KEY_ID" \
          --arg sec "$AWS_SECRET_ACCESS_KEY" \
          '{"awsAuthenticationMethod": "manual", "awsApiKey": $kid, "awsSecretKey": $sec}')
      else
        s3_auth='{"awsAuthenticationMethod": "auto"}'
      fi

      jq -n \
        --arg id "$source_id" \
        --arg bucket "${STORAGE_BUCKET}" \
        --arg path "${STORAGE_PATH}" \
        --arg prefix "${KEY_PREFIX_PATTERN}" \
        --arg region "${AWS_REGION:-us-east-1}" \
        --arg pipeline "$pipeline" \
        --argjson eps "$eps_limit" \
        --argjson auth "$s3_auth" \
        '{
          id: $id,
          type: "s3",
          disabled: false,
          sendToRoutes: true,
          pipeline: $pipeline,
          throttleRatePerSec: $eps,
          conf: ($auth + {
            bucket: $bucket,
            path: ($path + $prefix),
            region: $region,
            recurse: true,
            maxBatchSize: 10
          })
        }'
      ;;
    filesystem)
      jq -n \
        --arg id "$source_id" \
        --arg path "${STORAGE_PATH}${KEY_PREFIX_PATTERN}" \
        --arg pipeline "$pipeline" \
        --argjson eps "$eps_limit" \
        '{
          id: $id,
          type: "file",
          disabled: false,
          sendToRoutes: true,
          pipeline: $pipeline,
          throttleRatePerSec: $eps,
          conf: {
            path: $path,
            recurse: true,
            mode: "batch"
          }
        }'
      ;;
    *)
      echo "null"
      ;;
  esac
}

# --- 2.1 & 2.2 & 2.3 & 2.4 Create/update the replay source ------------------
echo "-- Tasks 2.1–2.4: Create/update Collector source '${SOURCE_ID}' --"
echo "[INFO] Type: ${STORAGE_TYPE} | EPS limit: ${REPLAY_EPS_LIMIT} | Pipeline: ${TEST_PIPELINE_ID}"
echo ""

SOURCE_BODY=$(build_source_body "$SOURCE_ID" "$REPLAY_EPS_LIMIT" "$TEST_PIPELINE_ID")
if [[ "$SOURCE_BODY" == "null" ]]; then
  fail "Unknown STORAGE_TYPE '${STORAGE_TYPE}' — cannot build source config"
  exit 1
fi

# Check if source already exists
EXISTING=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${SOURCE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
EXISTING_HTTP=$(echo "$EXISTING" | tail -1)

if [[ "$EXISTING_HTTP" == "200" ]]; then
  echo "[INFO] Source '${SOURCE_ID}' already exists — updating"
  UPSERT_METHOD="PUT"
  UPSERT_URL="${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${SOURCE_ID}"
else
  UPSERT_METHOD="POST"
  UPSERT_URL="${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs"
fi

UPSERT_RESULT=$(curl -s -w "\n%{http_code}" -X "$UPSERT_METHOD" \
  "$UPSERT_URL" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "$SOURCE_BODY" \
  2>/dev/null || echo -e "null\n000")

UPSERT_HTTP=$(echo "$UPSERT_RESULT" | tail -1)
UPSERT_BODY=$(echo "$UPSERT_RESULT" | head -1)

if [[ "$UPSERT_HTTP" == "200" || "$UPSERT_HTTP" == "201" ]]; then
  CREATED_ID=$(echo "$UPSERT_BODY" | jq -r '.id // empty')
  pass "Task 2.1: Collector source '${CREATED_ID:-${SOURCE_ID}}' created/updated (HTTP ${UPSERT_HTTP})"
  pass "Task 2.2: Storage path and time-range filter configured (${STORAGE_TYPE}://${STORAGE_PATH}${KEY_PREFIX_PATTERN})"
  pass "Task 2.3: EPS rate limit set to ${REPLAY_EPS_LIMIT} events/sec"
  pass "Task 2.4: Pipeline '${TEST_PIPELINE_ID}' assigned to replay source"
  echo "$SOURCE_ID" > "${SCRIPT_DIR}/.replay_source_id"
else
  fail "Failed to create/update replay source — HTTP ${UPSERT_HTTP}"
  echo "[DETAIL] ${UPSERT_BODY:0:300}"
  echo ""
  echo "  [INFO] Manual fallback — create the source in Cribl UI:"
  echo "  Cribl UI > Sources > Add Source > Collector:"
  echo "    - Type:          ${STORAGE_TYPE}"
  [[ "$STORAGE_TYPE" == "s3" ]] && echo "    - Bucket:        ${STORAGE_BUCKET}"
  echo "    - Path/Prefix:   ${STORAGE_PATH}${KEY_PREFIX_PATTERN}"
  echo "    - Pipeline:      ${TEST_PIPELINE_ID}"
  echo "    - EPS Limit:     ${REPLAY_EPS_LIMIT}"
  echo "    - ID:            ${SOURCE_ID}"
  if [[ -t 0 ]]; then
    read -rp "  Press Enter once the source has been created manually... "
    echo "$SOURCE_ID" > "${SCRIPT_DIR}/.replay_source_id"
    pass "Manual source creation acknowledged (tasks 2.1–2.4)"
  fi
fi
echo ""

# --- Verify source is retrievable --------------------------------------------
VERIFY_RESP=$(curl -s -w "\n%{http_code}" -X GET \
  "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs/${SOURCE_ID}" \
  -H "Authorization: Bearer ${CRIBL_TOKEN}" \
  -H "Accept: application/json" \
  2>/dev/null || echo -e "null\n000")
VERIFY_HTTP=$(echo "$VERIFY_RESP" | tail -1)

if [[ "$VERIFY_HTTP" == "200" ]]; then
  pass "Replay source '${SOURCE_ID}' is present and retrievable via API"
else
  fail "Cannot verify replay source '${SOURCE_ID}' — HTTP ${VERIFY_HTTP}"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
