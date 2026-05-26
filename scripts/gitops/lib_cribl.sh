#!/usr/bin/env bash
# =============================================================================
# lib_cribl.sh
# Shared helper functions for Cribl API calls.
# Source this file from individual test scripts — do not run it directly.
# =============================================================================

# Obtain a bearer token from the Cribl authentication endpoint.
# Usage: cribl_auth <base_url> <client_id> <client_secret>
# Exports: CRIBL_TOKEN
cribl_auth() {
  local base_url="$1"
  local client_id="$2"
  local client_secret="$3"

  local response
  response=$(curl -sf -X POST \
    "${base_url}/api/v1/auth/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=client_credentials" \
    --data-urlencode "client_id=${client_id}" \
    --data-urlencode "client_secret=${client_secret}") || {
    echo "[ERROR] Authentication request to ${base_url} failed (connection error or HTTP ≥4xx)"
    return 1
  }

  CRIBL_TOKEN=$(echo "$response" | jq -r '.token // .access_token // empty')
  if [[ -z "$CRIBL_TOKEN" ]]; then
    echo "[ERROR] Could not extract token from auth response: ${response}"
    return 1
  fi
  echo "[INFO] Authenticated to ${base_url}"
}

# Make an authenticated GET request to the Cribl API.
# Usage: cribl_get <base_url> <path>
# Returns: response body on stdout
cribl_get() {
  local base_url="$1"
  local path="$2"
  curl -sf -X GET \
    "${base_url}${path}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Accept: application/json"
}

# Make an authenticated PATCH request to the Cribl API.
# Usage: cribl_patch <base_url> <path> <json_body>
cribl_patch() {
  local base_url="$1"
  local path="$2"
  local body="$3"
  curl -sf -X PATCH \
    "${base_url}${path}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$body"
}

# Make an authenticated PUT request to the Cribl API.
# Usage: cribl_put <base_url> <path> <json_body>
cribl_put() {
  local base_url="$1"
  local path="$2"
  local body="$3"
  curl -sf -X PUT \
    "${base_url}${path}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$body"
}

# Make an authenticated POST request to the Cribl API.
# Usage: cribl_post <base_url> <path> <json_body>
cribl_post() {
  local base_url="$1"
  local path="$2"
  local body="${3:-{}}"
  curl -sf -X POST \
    "${base_url}${path}" \
    -H "Authorization: Bearer ${CRIBL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$body"
}

# Assert that a jq expression evaluates to a non-empty, non-null, non-false value.
# Usage: assert_jq <json> <jq_expression> <description>
assert_jq() {
  local json="$1"
  local expr="$2"
  local description="$3"
  local result
  result=$(echo "$json" | jq -r "$expr" 2>/dev/null)
  if [[ -n "$result" && "$result" != "null" && "$result" != "false" ]]; then
    echo "[PASS] ${description} (value: ${result})"
    return 0
  else
    echo "[FAIL] ${description} — expression '${expr}' returned '${result}'"
    return 1
  fi
}

# Assert an exact string value.
# Usage: assert_equals <actual> <expected> <description>
assert_equals() {
  local actual="$1"
  local expected="$2"
  local description="$3"
  if [[ "$actual" == "$expected" ]]; then
    echo "[PASS] ${description}"
    return 0
  else
    echo "[FAIL] ${description} — expected '${expected}', got '${actual}'"
    return 1
  fi
}
