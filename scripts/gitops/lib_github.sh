#!/usr/bin/env bash
# =============================================================================
# lib_github.sh
# Shared helper functions for GitHub REST API calls.
# Source this file from individual test scripts — do not run it directly.
# =============================================================================

# Make an authenticated GET request to the GitHub API.
# Usage: gh_get <path>
gh_get() {
  local path="$1"
  curl -sf \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "https://api.github.com${path}"
}

# Make an authenticated POST request to the GitHub API.
# Usage: gh_post <path> <json_body>
gh_post() {
  local path="$1"
  local body="$2"
  curl -sf -X POST \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -H "Content-Type: application/json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    -d "$body" \
    "https://api.github.com${path}"
}

# Make an authenticated PUT request to the GitHub API.
# Usage: gh_put <path> <json_body>
gh_put() {
  local path="$1"
  local body="$2"
  curl -sf -X PUT \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -H "Content-Type: application/json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    -d "$body" \
    "https://api.github.com${path}"
}

# Make an authenticated PATCH request to the GitHub API.
# Usage: gh_patch <path> <json_body>
gh_patch() {
  local path="$1"
  local body="$2"
  curl -sf -X PATCH \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -H "Content-Type: application/json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    -d "$body" \
    "https://api.github.com${path}"
}

# Get the SHA of the HEAD commit for a branch.
# Usage: gh_branch_sha <owner> <repo> <branch>
gh_branch_sha() {
  local owner="$1"
  local repo="$2"
  local branch="$3"
  gh_get "/repos/${owner}/${repo}/git/ref/heads/${branch}" | jq -r '.object.sha'
}
