#!/usr/bin/env bash
# Storage warning for the free object storage allowance (spec 015 US7, FR-019; research R8;
# data-model.md Storage check). Oracle bills registry images as object storage, so they are assumed to
# share the free 20 GiB with the media stores. No Oracle metric for registry storage could be
# confirmed (research V6), so the daily registry-cleanup run sums the parts itself and, at or above the
# threshold, sends a WARNING to the prod-alerts topic: the production alarm route.
#
#   usage: scripts/registry-storage.sh <compartment_id> <warn_gib>
#   needs: OCI CLI (profile from OCI_CLI_PROFILE), jq; optional GITHUB_RUN_URL for the message
#
# Exit codes: 0 under the threshold; 1 at or above it (message sent; runbook registry-storage);
# 2 usage or API error, or a size missing from a response (never a silent pass).
set -euo pipefail

# jq on Windows ends lines with CR; strip it.
jq() { command jq "$@" | tr -d '\r'; }

readonly BUCKETS=(ai-media-prod ai-media-staging)
readonly PREFIX="fabrica/"
readonly TOPIC="prod-alerts"

compartment="${1:-}"
warn_gib="${2:-}"
if [[ "$compartment" != ocid1.compartment.* || ! "$warn_gib" =~ ^[0-9]+$ ]]; then
  echo "usage: scripts/registry-storage.sh <compartment_id> <warn_gib>  (warn_gib a whole number)" >&2
  exit 2
fi

api_error() {
  echo "::error::storage check: $1 (runbook registry-storage)." >&2
  exit 2
}

# Registry: per repository the larger of its layer bytes and its billable size (whole GB).
repos="$(oci artifacts container repository list --compartment-id "$compartment" --all)" || api_error "listing repositories failed"
registry="$(jq -r --arg p "$PREFIX" '
  [(.data.items? // .data // [])[] | select(."display-name" | startswith($p))
   | if (."layers-size-in-bytes" == null and ."billable-size-in-gbs" == null) then "missing"
     else ([(."layers-size-in-bytes" // 0), ((."billable-size-in-gbs" // 0) * 1073741824)] | max) end]
  | if any(. == "missing") then "missing" else (add // 0 | floor) end' <<<"$repos")"
[[ "$registry" =~ ^[0-9]+$ ]] || api_error "a repository has no size in the listing"

namespace="$(oci os ns get | jq -r '.data')" || api_error "reading the namespace failed"
media=0
for b in "${BUCKETS[@]}"; do
  size="$(oci os bucket get --namespace "$namespace" --bucket-name "$b" --fields approximateSize | jq -r '.data."approximate-size" // "missing"')" ||
    api_error "reading bucket $b failed"
  [[ "$size" =~ ^[0-9]+$ ]] || api_error "bucket $b has no approximate size"
  media=$((media + size))
done

total=$((registry + media))
threshold=$((warn_gib * 1073741824))
gib() { awk -v b="$1" 'BEGIN { printf "%.2f", b / 1073741824 }'; }
summary="registry $(gib "$registry") GiB + media $(gib "$media") GiB = $(gib "$total") GiB; threshold ${warn_gib} GiB of the free 20 GiB"
echo "Object storage: $summary."

if [[ "$total" -lt "$threshold" ]]; then
  echo "Storage is under the threshold."
  exit 0
fi

title="WARNING: object storage above ${warn_gib} GiB (runbook registry-storage)"
topic="$(oci ons topic list --compartment-id "$compartment" --all | jq -r --arg n "$TOPIC" '[.data[]? | select(.name == $n) | ."topic-id"] | if length == 1 then .[0] else "" end')" ||
  api_error "listing topics failed"
[[ "$topic" == ocid1.onstopic.* ]] || api_error "found no single $TOPIC topic"
body="$(printf '%s\nSeverity: WARNING. Free allowance: 20 GiB of object storage, shared by the registry and the media stores.\nWhat to do: docs/runbook.md#registry-storage\nRun: %s\n' "$summary" "${GITHUB_RUN_URL:-local}")"
oci ons message publish --topic-id "$topic" --title "$title" --body "$body" > /dev/null || api_error "sending the warning failed"
echo "$title: sent to $TOPIC."
exit 1
