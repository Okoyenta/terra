#!/usr/bin/env bash
# Daily clean-up of fabrica's app images (spec 015 US5, FR-011 to FR-014; research R5, R9;
# data-model.md Clean-up rule). Run by .github/workflows/registry-cleanup.yml with the registry-cleanup
# identity, which may delete images under fabrica/ and nothing else. Oracle's own retention policy is
# console-only and cannot keep "the newest 5", so this script is the rule.
#
#   usage: scripts/registry-cleanup.sh [--dry-run] --protected <file> <compartment_id>
#   needs: OCI CLI (profile from OCI_CLI_PROFILE), jq
#   settings (environment): KEEP_NEWEST (>= 5), MIN_AGE_DAYS (>= 0), UNLABELLED_DAYS (>= 1),
#                           MAX_DELETIONS (>= 1); NOW (ISO time, tests only)
#
# <file> is scripts/pons-protected.py's output: "<repository> <digest> <environment> current|previous" per line,
# the versions pons's version files name now and before their last change (pons contract registry-cleanup.md).
# It may be empty. Without it the run does not start: the workflow passes --dry-run instead when pons's files
# could not be read, so that such a run deletes nothing.
#
# Per repository under fabrica/, an image is KEPT if any of:
#   -  the repository is held (HELD_REPOSITORIES): nothing in it is ever deleted. fabrica/sites holds many
#      sites' images, and the rules below count per repository, so they could delete one that runs. The hold
#      ends when pons's sites file can be read for the digests in use (spec 017 research R8);
#   0. its digest is named in <file> for that repository (pons runs it, or would roll back to it);
#   1. it carries a deploy label (DEPLOY_LABELS);
#   2. it is among the KEEP_NEWEST newest labelled images;
#   3. it is labelled and younger than MIN_AGE_DAYS;
#   4. it is unlabelled and younger than UNLABELLED_DAYS, or the repository holds an image index, or
#      its media type is unknown (an index's parts are unlabelled; research R9, V7).
# Everything else is deleted. A deleted image can be restored for 48 hours (runbook
# registry-image-restore).
#
# Exit codes: 0 done (or nothing to do); 1 a guard stopped the run before any delete (more than
# MAX_DELETIONS, or a repository would lose every labelled image); 2 usage or API error, nothing
# deleted after the error. Prints one line per image; never prints credentials.
set -euo pipefail

# jq on Windows ends lines with CR; strip it so ids and JSON pass between calls unchanged.
jq() { command jq "$@" | tr -d '\r'; }

readonly DEPLOY_LABELS='["prod","prod-previous","staging","staging-previous"]'
readonly PREFIX="fabrica/"
readonly HELD_REPOSITORIES='["fabrica/sites"]'
readonly INDEX_TYPES='["application/vnd.oci.image.index.v1+json","application/vnd.docker.distribution.manifest.list.v2+json"]'

usage() {
  echo "usage: scripts/registry-cleanup.sh [--dry-run] --protected <file> <compartment_id>; $1 (runbook registry-cleanup-failed)" >&2
  exit 2
}

dry_run=false
protected_file=""
while [[ "${1:-}" == --* ]]; do
  case "$1" in
    --dry-run) dry_run=true; shift ;;
    --protected) protected_file="${2:-}"; shift 2 || usage "--protected needs a file" ;;
    *) usage "unknown option $1" ;;
  esac
done
compartment="${1:-}"
[[ "$compartment" == ocid1.compartment.* ]] || usage "the compartment OCID is required"
[[ -n "$protected_file" && -r "$protected_file" ]] || usage "--protected <file> (scripts/pons-protected.py's list) is required"
# Lines of "<repository> <digest> <environment> <kind>"; anything else stops the run.
protected="$(tr -d '\r' < "$protected_file" | jq -R -s -c '
  [split("\n")[] | select(length > 0) | split(" ")
   | if length == 4 and (.[0] | startswith("fabrica/")) and (.[1] | test("^sha256:[0-9a-z]+$"))
     then {repo: .[0], digest: .[1], why: "\(.[2]) \(.[3])"} else error("bad line") end]')" ||
  usage "the --protected file has a line that is not \"<repository> <digest> <environment> <kind>\""
keep_newest="${KEEP_NEWEST:-5}"
min_age="${MIN_AGE_DAYS:-30}"
unlabelled_days="${UNLABELLED_DAYS:-7}"
max_deletions="${MAX_DELETIONS:-20}"
[[ "$keep_newest" =~ ^[0-9]+$ && "$keep_newest" -ge 5 ]] || usage "KEEP_NEWEST must be a whole number of at least 5 (spec 015 FR-011)"
[[ "$min_age" =~ ^[0-9]+$ ]] || usage "MIN_AGE_DAYS must be a whole number of days"
[[ "$unlabelled_days" =~ ^[0-9]+$ && "$unlabelled_days" -ge 1 ]] || usage "UNLABELLED_DAYS must be at least 1"
[[ "$max_deletions" =~ ^[0-9]+$ && "$max_deletions" -ge 1 ]] || usage "MAX_DELETIONS must be at least 1"
now="${NOW:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"

api_error() {
  echo "::error::registry clean-up: $1 failed; nothing more is deleted (runbook registry-cleanup-failed)." >&2
  exit 2
}

# 1. Every available image under fabrica/, with all its labels (the list gives one label only).
list="$(oci artifacts container image list --compartment-id "$compartment" --all --lifecycle-state AVAILABLE)" ||
  api_error "listing images"
ids="$(jq -r --arg p "$PREFIX" '(.data.items? // .data // [])[] | select(."repository-name" | startswith($p)) | .id' <<<"${list:-{\}}")"

images="[]"
for id in $ids; do
  one="$(oci artifacts container image get --image-id "$id")" || api_error "reading image $id"
  images="$(jq -c --argjson img "$(jq -c '.data' <<<"$one")" '. + [$img]' <<<"$images")"
done

# 2. Decide (data-model.md Clean-up rule). Ages in days from NOW.
decisions="$(jq -c \
  --arg now "$now" --argjson deploy "$DEPLOY_LABELS" --argjson index_types "$INDEX_TYPES" --argjson held "$HELD_REPOSITORIES" --argjson protected "$protected" \
  --argjson keep "$keep_newest" --argjson min_age "$min_age" --argjson unlabelled "$unlabelled_days" '
  def ts: sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601;
  ($now | ts) as $t
  | map({
      id, repo: ."repository-name", digest,
      labels: [.versions[]?.version],
      media: (."media-type" // null),
      age: ((($t - (."time-created" | ts)) / 86400) | floor),
      created: (."time-created" | ts)
    })
  | group_by(.repo)
  | map(
      . as $repo
      | ([$repo[] | select(.labels | length > 0)] | sort_by(-.created) | .[:$keep] | map(.id)) as $newest
      | ([$repo[] | .media] | any(. != null and (. as $m | $index_types | index($m)))) as $has_index
      | $repo[]
      | . + (
          (. as $img | [$protected[] | select(.repo == $img.repo and .digest == $img.digest) | .why]) as $named
          | if (.repo as $r | $held | index($r)) then {decision: "keep", reason: "held (every image of this repository)"}
          elif ($named | length > 0) then {decision: "keep", reason: "named by pons (\($named | unique | join(", ")))"}
          elif (.labels | any(. as $l | $deploy | index($l))) then {decision: "keep", reason: "deploy label"}
          elif (.id as $i | $newest | index($i)) then {decision: "keep", reason: "newest \($keep)"}
          elif (.labels | length > 0) and .age < $min_age then {decision: "keep", reason: "younger than \($min_age) days"}
          elif (.labels | length > 0) then {decision: "delete", reason: "labelled, \(.age) days old, not in use"}
          elif .age < $unlabelled then {decision: "keep", reason: "unlabelled, younger than \($unlabelled) days"}
          elif $has_index then {decision: "keep", reason: "unlabelled; repository holds an image index"}
          elif .media == null then {decision: "keep", reason: "unlabelled; media type unknown (report only)"}
          else {decision: "delete", reason: "unlabelled, \(.age) days old"}
          end)
    )
  | flatten' <<<"$images")"

jq -r '.[] | "\(.repo) | \(if (.labels | length) > 0 then (.labels | join(",")) else "-" end) | \(.digest) | \(.id | split(".") | last) | \(.decision) | \(.reason)"' <<<"$decisions"

# 3. Guards, before any delete.
count="$(jq '[.[] | select(.decision == "delete")] | length' <<<"$decisions")"
emptied="$(jq -r 'group_by(.repo)[] | select(any(.labels | length > 0) and all(.decision == "delete" or (.labels | length) == 0)) | .[0].repo' <<<"$decisions")"
if [[ -n "$emptied" ]]; then
  echo "::error::registry clean-up: would delete every labelled image of $emptied; stopped, nothing deleted (runbook registry-cleanup-failed)." >&2
  exit 1
fi
if [[ "$count" -gt "$max_deletions" ]]; then
  echo "::error::registry clean-up: $count images to delete, more than MAX_DELETIONS ($max_deletions); stopped, nothing deleted (runbook registry-cleanup-failed)." >&2
  exit 1
fi

# 4. Delete.
if [[ "$dry_run" == true ]]; then
  echo "Dry run: $count image(s) would be deleted; nothing deleted."
  exit 0
fi
for id in $(jq -r '.[] | select(.decision == "delete") | .id' <<<"$decisions"); do
  oci artifacts container image delete --image-id "$id" --force > /dev/null || api_error "deleting image $id"
done
echo "Deleted $count image(s)."
