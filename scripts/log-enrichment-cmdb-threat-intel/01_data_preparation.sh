#!/usr/bin/env bash
# =============================================================================
# 01_data_preparation.sh
# Tasks 1.1 – 1.3: Data preparation for enrichment lookups
#   1.1 Verify CMDB CSV has required fields: asset_identifier, owner,
#       environment, asset_criticality
#   1.2 Verify TI feed CSV has required fields: indicator, reputation_score,
#       threat_category
#   1.3 Scan both CSVs for PII-like patterns (email, phone) and report
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.env"

PASS=0; FAIL=0
pass() { echo "[PASS] $1"; ((PASS++)); }
fail() { echo "[FAIL] $1"; ((FAIL++)); }

echo "=== Task 1: Data Preparation ==="
echo ""

# --- 1.1 Verify CMDB CSV file ------------------------------------------------
echo "-- Task 1.1: Verify CMDB CSV at '${CMDB_CSV_PATH}' --"

if [[ ! -f "$CMDB_CSV_PATH" ]]; then
  fail "CMDB CSV not found at '${CMDB_CSV_PATH}'"
  echo "      Action: Export ServiceNow CMDB records to a CSV with columns:"
  echo "        asset_identifier, owner, environment, asset_criticality"
  echo "      Set CMDB_CSV_PATH in config.env to the file path."
else
  # Check header row for required fields
  CMDB_HEADER=$(head -1 "$CMDB_CSV_PATH" | tr ',' '\n' | tr -d '"' | tr -d ' ')
  CMDB_MISSING=()
  for field in asset_identifier owner environment asset_criticality; do
    if ! echo "$CMDB_HEADER" | grep -qi "^${field}$"; then
      CMDB_MISSING+=("$field")
    fi
  done

  if [[ ${#CMDB_MISSING[@]} -eq 0 ]]; then
    CMDB_ROWS=$(tail -n +2 "$CMDB_CSV_PATH" | grep -c '.' || echo 0)
    pass "CMDB CSV has all required columns — ${CMDB_ROWS} data rows found (task 1.1)"
  else
    fail "CMDB CSV missing required columns: ${CMDB_MISSING[*]}"
    echo "      Expected columns: asset_identifier, owner, environment, asset_criticality"
    echo "      Found header: $(head -1 "$CMDB_CSV_PATH")"
  fi
fi
echo ""

# --- 1.2 Verify TI feed CSV file ---------------------------------------------
echo "-- Task 1.2: Verify TI feed CSV at '${TI_CSV_PATH}' --"

if [[ ! -f "$TI_CSV_PATH" ]]; then
  fail "TI feed CSV not found at '${TI_CSV_PATH}'"
  echo "      Action: Obtain a threat intelligence snapshot CSV with columns:"
  echo "        indicator, reputation_score, threat_category"
  echo "      Set TI_CSV_PATH in config.env to the file path."
else
  TI_HEADER=$(head -1 "$TI_CSV_PATH" | tr ',' '\n' | tr -d '"' | tr -d ' ')
  TI_MISSING=()
  for field in indicator reputation_score threat_category; do
    if ! echo "$TI_HEADER" | grep -qi "^${field}$"; then
      TI_MISSING+=("$field")
    fi
  done

  if [[ ${#TI_MISSING[@]} -eq 0 ]]; then
    TI_ROWS=$(tail -n +2 "$TI_CSV_PATH" | grep -c '.' || echo 0)
    pass "TI feed CSV has all required columns — ${TI_ROWS} data rows found (task 1.2)"
  else
    fail "TI feed CSV missing required columns: ${TI_MISSING[*]}"
    echo "      Expected columns: indicator, reputation_score, threat_category"
    echo "      Found header: $(head -1 "$TI_CSV_PATH")"
  fi
fi
echo ""

# --- 1.3 Scan for PII-like patterns ------------------------------------------
echo "-- Task 1.3: Scan CSVs for PII-like patterns --"

PII_FOUND=false

scan_pii() {
  local file="$1"
  local label="$2"

  [[ ! -f "$file" ]] && echo "  [SKIP] ${label} not found" && return

  # Email addresses
  EMAIL_COUNT=$(grep -cE '[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}' "$file" || echo 0)
  # Phone-like patterns (sequences of 10–15 digits, possibly with spaces/dashes)
  PHONE_COUNT=$(grep -cE '\b(\+?[0-9][\s\-.]?){9,14}[0-9]\b' "$file" || echo 0)

  if [[ $EMAIL_COUNT -gt 0 || $PHONE_COUNT -gt 0 ]]; then
    echo "  [WARN] ${label}: ${EMAIL_COUNT} email-like pattern(s), ${PHONE_COUNT} phone-like pattern(s)"
    PII_FOUND=true
  else
    echo "  [OK]   ${label}: No email or phone patterns detected"
  fi
}

scan_pii "$CMDB_CSV_PATH" "CMDB CSV"
scan_pii "$TI_CSV_PATH"   "TI feed CSV"

if [[ "$PII_FOUND" == "true" ]]; then
  fail "PII-like patterns found in one or more CSV files — review and sanitise before uploading (task 1.3)"
  echo "      Action: Remove or mask personal contact details; retain only:"
  echo "        - CMDB: asset_identifier, owner (team name OK), environment, asset_criticality"
  echo "        - TI:   indicator (IP/domain), reputation_score, threat_category"
else
  pass "No PII-like patterns detected in CSV files (task 1.3)"
fi
echo ""

# --- Summary ------------------------------------------------------------------
echo "=== Task 1 Summary: ${PASS} passed, ${FAIL} failed ==="
[[ "$FAIL" -eq 0 ]] && exit 0 || exit 1
