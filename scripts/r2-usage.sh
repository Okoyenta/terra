#!/usr/bin/env bash
# Weekly R2 storage check (spec 008 FR-016; research R4). Cloudflare offers no usage alert for R2
# on this plan, so the drift workflow runs this after the global plan.
#
#   usage: CLOUDFLARE_API_TOKEN=<read token> CLOUDFLARE_ACCOUNT_ID=<id> scripts/r2-usage.sh <threshold_bytes>
#   needs: curl, jq
#
# Exit codes: 0 under the threshold; 1 at or above it (WARNING, runbook r2-usage); 2 on an API or
# usage error. Prints totals only, never the token.
#
# Source: GET /accounts/{id}/r2/metrics (Standard class: published objects plus unfinished
# uploads, payload plus metadata). Research R4 verify: if the endpoint or its fields differ at the
# first run, switch to the GraphQL r2StorageAdaptiveGroups dataset, which needs "Account Analytics
# Read" on the read token (bootstrap).
set -euo pipefail

threshold="${1:-}"
if [[ ! "$threshold" =~ ^[0-9]+$ ]] || [[ "$threshold" -lt 1 ]]; then
  echo "usage: scripts/r2-usage.sh <threshold_bytes>  (a whole number of bytes, at least 1)" >&2
  exit 2
fi
: "${CLOUDFLARE_API_TOKEN:?CLOUDFLARE_API_TOKEN (the read-only token) is required}"
: "${CLOUDFLARE_ACCOUNT_ID:?CLOUDFLARE_ACCOUNT_ID is required}"

api="https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/r2/metrics"

# The token goes in a header read from stdin, so it is never on a command line.
if ! body="$(printf 'header = "Authorization: Bearer %s"\n' "$CLOUDFLARE_API_TOKEN" |
  curl --silent --show-error --fail-with-body --max-time 60 --config - "$api")"; then
  echo "::error::R2 usage check: the metrics request failed (runbook r2-usage)." >&2
  printf '%s\n' "$body" | jq -c '.errors? // empty' >&2 2>/dev/null || true
  exit 2
fi

if [[ "$(jq -r '.success' <<<"$body")" != "true" ]]; then
  echo "::error::R2 usage check: the API returned success=false (runbook r2-usage)." >&2
  jq -c '.errors' <<<"$body" >&2 || true
  exit 2
fi

# Missing parts count as 0; a missing Standard block is an error, not a silent pass.
if [[ "$(jq -r '.result.standard == null' <<<"$body")" == "true" ]]; then
  echo "::error::R2 usage check: no Standard storage block in the response; see research R4 (verify)." >&2
  exit 2
fi
total="$(jq -r '
  [.result.standard.published, .result.standard.uploaded]
  | map((.payloadSize // 0) + (.metadataSize // 0)) | add | floor' <<<"$body")"

gb() { awk -v b="$1" 'BEGIN { printf "%.2f", b / 1073741824 }'; }

echo "R2 Standard storage: ${total} bytes ($(gb "$total") GB); threshold ${threshold} bytes ($(gb "$threshold") GB)."

if [[ "$total" -ge "$threshold" ]]; then
  echo "WARNING: R2 storage above $(gb "$threshold") GB (runbook r2-usage)."
  exit 1
fi
echo "R2 storage is under the threshold."
