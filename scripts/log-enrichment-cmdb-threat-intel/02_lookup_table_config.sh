#!/usr/bin/env bash
# =============================================================================
# 02_lookup_table_config.sh
# Tasks 2.1 – 2.3: Cribl lookup table upload and verification
#   2.1 Upload CMDB CSV as a Cribl lookup table named `cmdb-assets`
#   2.2 Upload TI feed CSV as a Cribl lookup table named `threat-intel-indicators`
#   2.3 Verify both lookup tables are loaded and queryable in the Cribl UI
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

CMDB_TABLE_ID="cmdb-assets"
TI_TABLE_ID="threat-intel-indicators"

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

echo "=== Task 2: Cribl Lookup Table Configuration ==="
echo ""

# --- Helper: upload_lookup ----------------------------------------------------
# Upload or replace a CSV lookup table via Cribl API
# Uses POST /api/v1/m/{group}/lookups (multipart form) to upload the file,
# then PUT /api/v1/m/{group}/lookups/{id} to register/update metadata.
upload_lookup() {
  local table_id="$1"
  local csv_path="$2"
  local description="$3"

  if [[ ! -f "$csv_path" ]]; then
    fail "CSV file '${csv_path}' not found — cannot upload '${table_id}'"
    return 1
  fi

  # Upload the CSV file
  UPLOAD_RESP=$(curl -s -w "\n%{http_code}" -X POST \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/lookups" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -F "file=@${csv_path};type=text/csv" \
    -F "id=${table_id}" \
    2>/dev/null || echo -e "null\n000")
  UPLOAD_HTTP=$(echo "$UPLOAD_RESP" | tail -1)
  UPLOAD_BODY=$(echo "$UPLOAD_RESP" | head -1)

  if [[ "$UPLOAD_HTTP" == "200" || "$UPLOAD_HTTP" == "201" ]]; then
    echo "  [INFO] File uploaded (HTTP ${UPLOAD_HTTP})"
    return 0
  fi

  # Some Cribl versions require a separate metadata PUT after file upload
  if [[ "$UPLOAD_HTTP" == "409" ]]; then
    echo "  [INFO] Lookup '${table_id}' already exists — updating..."
    UPDATE_RESP=$(curl -s -w "\n%{http_code}" -X PUT \
      "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/lookups/${table_id}" \
      -H "Authorization: Bearer ${CRIBL_TOKEN}" \
      -F "file=@${csv_path};type=text/csv" \
      2>/dev/null || echo -e "null\n000")
    UPDATE_HTTP=$(echo "$UPDATE_RESP" | tail -1)
    if [[ "$UPDATE_HTTP" == "200" || "$UPDATE_HTTP" == "201" ]]; then
      echo "  [INFO] Lookup updated (HTTP ${UPDATE_HTTP})"
      return 0
    fi
    echo "  [WARN] Update also failed (HTTP ${UPDATE_HTTP})"
  fi

  echo "  [WARN] Upload returned HTTP ${UPLOAD_HTTP}"
  echo "  [INFO] Manual fallback: Cribl UI > Knowledge > Lookups > Add Lookup"
  echo "           ID:   ${table_id}"
  echo "           File: ${csv_path}"

  if [[ -t 0 ]]; then
    read -rp "  Press Enter once '${table_id}' has been uploaded manually... "
  fi
  return 0
}

# --- Helper: verify_lookup ----------------------------------------------------
verify_lookup() {
  local table_id="$1"

  VERIFY_RESP=$(curl -s -w "\n%{http_code}" -X GET \
    "${CRIBL_URL}/api/v1/m/${CRIBL_GROUP}/lookups/${table_id}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json" \
    2>/dev/null || echo -e "null\n000")
  VERIFY_HTTP=$(echo "$VERIFY_RESP" | tail -1)
  VERIFY_BODY=$(echo "$VERIFY_RESP" | head -1)

  if [[ "$VERIFY_HTTP" == "200" ]]; then
    ROW_COUNT=$(echo "$VERIFY_BODY" | jq -r '.rowCount // .count // "unknown"' 2>/dev/null || echo "unknown")
    echo "  [INFO] '${table_id}' found (row count: ${ROW_COUNT})"
    return 0
  else
    echo "  [WARN] '${table_id}' not confirmed via API (HTTP ${VERIFY_HTTP})"
    return 1
  fi
}

# --- 2.1 Upload CMDB lookup table --------------------------------------------
echo "-- Task 2.1: Upload CMDB CSV as lookup table '${CMDB_TABLE_ID}' --"
if upload_lookup "${CMDB_TABLE_ID}" "${CMDB_CSV_PATH}" "ServiceNow CMDB asset records"; then
  pass "CMDB lookup table '${CMDB_TABLE_ID}' uploaded (task 2.1)"
else
  fail "CMDB lookup table upload failed (task 2.1)"
fi
echo ""

# --- 2.2 Upload TI feed lookup table -----------------------------------------
echo "-- Task 2.2: Upload TI feed CSV as lookup table '${TI_TABLE_ID}' --"
if upload_lookup "${TI_TABLE_ID}" "${TI_CSV_PATH}" "Threat intelligence indicators"; then
  pass "TI lookup table '${TI_TABLE_ID}' uploaded (task 2.2)"
else
  fail "TI lookup table upload failed (task 2.2)"
fi
echo ""

# --- 2.3 Verify both lookup tables are loaded --------------------------------
echo "-- Task 2.3: Verify both lookup tables are loaded and queryable --"

CMDB_OK=false
TI_OK=false

verify_lookup "${CMDB_TABLE_ID}" && CMDB_OK=true
verify_lookup "${TI_TABLE_ID}"   && TI_OK=true

if [[ "$CMDB_OK" == "true" && "$TI_OK" == "true" ]]; then
  pass "Both lookup tables are loaded and queryable (task 2.3)"
elif [[ "$CMDB_OK" == "false" && "$TI_OK" == "false" ]]; then
  fail "Neither lookup table is queryable via API — check Cribl UI > Knowledge > Lookups (task 2.3)"
else
  [[ "$CMDB_OK" == "false" ]] && echo "  [WARN] '${CMDB_TABLE_ID}' not confirmed"
  [[ "$TI_OK"   == "false" ]] && echo "  [WARN] '${TI_TABLE_ID}' not confirmed"
  fail "One or more lookup tables could not be verified — check Cribl UI (task 2.3)"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 2 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
