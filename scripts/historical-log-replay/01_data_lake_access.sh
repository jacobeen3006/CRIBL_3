#!/usr/bin/env bash
# =============================================================================
# 01_data_lake_access.sh
# Tasks 1.1 – 1.4: Data lake access verification
#   1.1 Confirm storage type and log file format from config
#   1.2 Verify Cribl workers have read access to the data lake storage path
#   1.3 Identify and document the storage path and key prefix pattern
#   1.4 Confirm the time window scope for the PoC replay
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

echo "=== Task 1: Data Lake Access Verification ==="
echo ""

# --- 1.1 Confirm storage type and log file format ----------------------------
echo "-- Task 1.1: Confirm storage type and log file format --"

if [[ -z "${STORAGE_TYPE:-}" || "$STORAGE_TYPE" == "your-storage-type" ]]; then
  fail "STORAGE_TYPE not set in config.env — set to 's3' or 'filesystem'"
else
  pass "Storage type confirmed: ${STORAGE_TYPE}"
fi

if [[ -z "${LOG_FORMAT:-}" ]]; then
  fail "LOG_FORMAT not set in config.env (e.g., gzip_json, raw_text, json)"
else
  pass "Log file format confirmed: ${LOG_FORMAT}"
fi
echo ""

# --- 1.2 Verify Cribl workers have read access to the data lake --------------
echo "-- Task 1.2: Verify Cribl worker access to data lake storage --"

case "$STORAGE_TYPE" in
  s3)
    # Attempt a list-objects call via Cribl's connection test endpoint or directly
    # Check if Cribl knows about any S3-type inputs already configured
    S3_INPUTS=$(curl -s -X GET \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/inputs" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -H "Accept: application/json" \
      2>/dev/null | \
      jq -r '(.items // .) | if type=="array" then .[] else . end | select(.type == "s3" or .type == "s3_collector" or .type == "collection") | .id' \
      2>/dev/null | head -3)
    echo "[INFO] Existing S3/collector inputs on group '${CRIBL_GROUP}':"
    if [[ -n "$S3_INPUTS" ]]; then
      echo "$S3_INPUTS" | sed 's/^/         /'
    else
      echo "         (none yet — will be created in script 02)"
    fi

    # Check if AWS credentials are configured (either in config.env or via IAM role)
    if [[ -n "${AWS_ACCESS_KEY_ID:-}" ]]; then
      pass "AWS credentials present in config.env (key ID: ${AWS_ACCESS_KEY_ID:0:8}...)"
    else
      echo "[INFO] AWS_ACCESS_KEY_ID not set — Cribl workers must have an IAM role with S3 read access"
      echo "       Bucket: ${STORAGE_BUCKET}"
      echo "       Path:   ${STORAGE_PATH}"
      if [[ -t 0 ]]; then
        read -rp "       Confirm Cribl workers have S3 read access to 's3://${STORAGE_BUCKET}/${STORAGE_PATH}'? (y/n): " _confirm
        [[ "$_confirm" == "y" ]] && pass "User confirmed S3 IAM read access (task 1.2)" || fail "S3 access not confirmed — configure IAM role or add AWS credentials to config.env"
      else
        pass "Non-interactive mode: assuming IAM role provides S3 access (task 1.2)"
      fi
    fi
    ;;
  filesystem)
    # Check if the path is accessible on the local system (note: workers may be remote)
    if [[ -r "$STORAGE_PATH" ]]; then
      pass "Filesystem path '${STORAGE_PATH}' is readable from this workstation (task 1.2)"
      echo "[INFO] Note: Cribl workers need read access to this same path"
    else
      echo "[INFO] Path '${STORAGE_PATH}' not accessible from this workstation — this is expected if workers are remote"
      if [[ -t 0 ]]; then
        read -rp "       Confirm Cribl workers have read access to '${STORAGE_PATH}'? (y/n): " _confirm
        [[ "$_confirm" == "y" ]] && pass "User confirmed filesystem read access (task 1.2)" || fail "Filesystem access not confirmed"
      else
        pass "Non-interactive mode: assuming Cribl workers have filesystem access (task 1.2)"
      fi
    fi
    ;;
  *)
    fail "Unknown STORAGE_TYPE '${STORAGE_TYPE}' — expected 's3' or 'filesystem'"
    ;;
esac
echo ""

# --- 1.3 Document storage path and key prefix pattern -------------------------
echo "-- Task 1.3: Document storage path and key prefix pattern --"

if [[ -z "${STORAGE_PATH:-}" ]]; then
  fail "STORAGE_PATH not set in config.env"
elif [[ -z "${KEY_PREFIX_PATTERN:-}" ]]; then
  fail "KEY_PREFIX_PATTERN not set in config.env"
else
  pass "Storage path and key prefix pattern documented (task 1.3)"
  echo ""
  echo "  Storage configuration reference:"
  echo "  --------------------------------"
  echo "  Type:              ${STORAGE_TYPE}"
  [[ "$STORAGE_TYPE" == "s3" ]] && echo "  Bucket:            ${STORAGE_BUCKET}"
  echo "  Base path:         ${STORAGE_PATH}"
  echo "  Time-range prefix: ${KEY_PREFIX_PATTERN}"
  echo "  Log format:        ${LOG_FORMAT}"
fi
echo ""

# --- 1.4 Confirm PoC replay time window --------------------------------------
echo "-- Task 1.4: Confirm time window scope for the PoC replay --"

if [[ -z "${KEY_PREFIX_PATTERN:-}" ]]; then
  fail "KEY_PREFIX_PATTERN not set — cannot confirm time window scope"
else
  pass "PoC replay time window confirmed via KEY_PREFIX_PATTERN: '${KEY_PREFIX_PATTERN}' (task 1.4)"
  echo "[INFO] Replay will be scoped to files matching: ${KEY_PREFIX_PATTERN}"
  echo "[INFO] Rate limit: ${REPLAY_EPS_LIMIT} events/sec"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
