#!/usr/bin/env bash
# Owner-run proof of the media stores (spec 007 FR-020; research R10; quickstart §4.1-4.2).
# Run from the owner's laptop after the prod apply; paste the table into
# docs/proofs/0007-prod-media-storage.md.
#
#   usage: PONS_PROFILE=<pons> [OCI_CLI_PROFILE=<owner>] scripts/media-proof.sh
#   needs: OCI CLI, aws CLI v2, jq, base64; PROOF_PROD_VAULT, PROOF_REGION, PROOF_NAMESPACE
#
# No person sees a key: both S3 keys are read from the prod vault with pons's profile into shell
# variables only. They are never echoed, never written to disk, passed to each `aws` call through
# that call's environment, and unset on exit. Everything printed is a case and its result.
#
# Settings cases are written so that a wrongly allowed call changes nothing: versioning is set to
# the value it already has, the ACL to private.
#
# The prod history case leaves two tiny previous versions under proof/; they expire through the
# 30-day rule, which the day-32 follow-up checks (SC-004).
set -uo pipefail

: "${PONS_PROFILE:?PONS_PROFILE (the pons OCI CLI profile) is required}"
: "${PROOF_PROD_VAULT:?}" "${PROOF_REGION:?}" "${PROOF_NAMESPACE:?}"
owner="${OCI_CLI_PROFILE:-DEFAULT}"

prod_bucket="ai-media-prod"
staging_bucket="ai-media-staging"
endpoint="https://${PROOF_NAMESPACE}.compat.objectstorage.${PROOF_REGION}.oraclecloud.com"

fail=0
rows=()
work="$(mktemp -d)"
prod_id="" prod_secret="" staging_id="" staging_secret=""
cleanup() {
  unset prod_id prod_secret staging_id staging_secret
  rm -rf "$work"
}
trap cleanup EXIT

record() { # case expected actual
  local pass="yes"
  [[ "$2" != "$3" ]] && { pass="**NO**"; fail=1; }
  rows+=("| $1 | $2 | $3 | $pass |")
}

# Path-style addressing (OCI's S3 interface needs it) and checksums only when required (newer CLIs
# send headers OCI may refuse). No credentials in this file; it never reads the owner's AWS files.
cat >"$work/aws-config" <<'EOF'
[default]
s3 =
    addressing_style = path
request_checksum_calculation = when_required
response_checksum_validation = when_required
EOF

# s3 <prod|staging> <s3api op> [args...]: one call with that store's key in its environment only.
s3() {
  local which="$1"; shift
  local id secret
  if [[ "$which" == prod ]]; then id="$prod_id" secret="$prod_secret"; else id="$staging_id" secret="$staging_secret"; fi
  # Unset, not empty: aws CLI v2 reads AWS_PROFILE="" as a profile named "" and fails.
  env -u AWS_PROFILE -u AWS_DEFAULT_PROFILE -u AWS_SESSION_TOKEN \
    AWS_ACCESS_KEY_ID="$id" AWS_SECRET_ACCESS_KEY="$secret" \
    AWS_CONFIG_FILE="$work/aws-config" AWS_SHARED_CREDENTIALS_FILE=/dev/null \
    AWS_EC2_METADATA_DISABLED=true AWS_PAGER="" \
    aws --endpoint-url "$endpoint" --region "$PROOF_REGION" s3api "$@"
}

# Denied means the server refused, never any other error, so a typo or an outage is not a pass.
# OCI answers some refusals as "not found", like the native API does.
refused_re='AccessDenied|Forbidden|NoSuchBucket|BucketNotFound|NotAuthorized|\(403\)|\(404\)'

allowed() { # description, s3 args...
  local desc="$1"; shift
  if s3 "$@" >/dev/null 2>"$work/err"; then record "$desc" allowed allowed; else record "$desc" allowed "DENIED: $(head -c 100 "$work/err" | tr '\n|' '  ')"; fi
}

denied() { # description, s3 args...
  local desc="$1"; shift
  if s3 "$@" >/dev/null 2>"$work/err"; then
    record "$desc" denied ALLOWED
  elif grep -qE "$refused_re" "$work/err"; then
    record "$desc" denied denied
  else
    record "$desc" denied "error: $(head -c 100 "$work/err" | tr '\n|' '  ')"
  fi
}

# jq on Windows ends lines with CRLF; strip it so values compare and keys sign correctly.
jqr() { jq -r "$@" | tr -d '\r'; }

# --- Keys: read from the vault with pons's profile (FR-013) ---------------------------------------
read_secret() { # name -> the decoded JSON on stdout, captured by the caller, never shown
  oci --profile "$PONS_PROFILE" secrets secret-bundle get-secret-bundle-by-name \
    --vault-id "$PROOF_PROD_VAULT" --secret-name "$1" \
    --query 'data."secret-bundle-content".content' --raw-output | tr -d '\r' | base64 -d # \r: Windows CLI
}

if ! prod_json="$(read_secret pons-media-prod-s3)" || ! staging_json="$(read_secret pons-media-staging-s3)"; then
  echo "Could not read the media secrets with profile $PONS_PROFILE." >&2
  exit 2
fi
prod_id="$(printf '%s' "$prod_json" | jqr .access_key_id)"
prod_secret="$(printf '%s' "$prod_json" | jqr .secret_access_key)"
staging_id="$(printf '%s' "$staging_json" | jqr .access_key_id)"
staging_secret="$(printf '%s' "$staging_json" | jqr .secret_access_key)"

# Each secret names its own bucket and the endpoint (FR-013); only field names are printed.
for pair in "pons-media-prod-s3:$prod_bucket:$prod_json" "pons-media-staging-s3:$staging_bucket:$staging_json"; do
  name="${pair%%:*}" rest="${pair#*:}"
  bucket="${rest%%:*}" json="${rest#*:}"
  got_bucket="$(printf '%s' "$json" | jqr .bucket)"
  got_endpoint="$(printf '%s' "$json" | jqr .endpoint)"
  [[ "$got_bucket" == "$bucket" ]] && r=yes || r=no
  record "$name names bucket $bucket" yes "$r"
  [[ "$got_endpoint" == "$endpoint" ]] && r=yes || r=no
  record "$name names the prod endpoint" yes "$r"
done
unset prod_json staging_json json

# --- Settings, read with the owner's profile (FR-002, FR-008 to FR-010a) --------------------------
bucket_field() { # bucket, field
  oci --profile "$owner" os bucket get -ns "$PROOF_NAMESPACE" -bn "$1" 2>/dev/null | jqr ".data.\"$2\""
}
rules() { # bucket -> "target action amount unit enabled" per rule, sorted
  oci --profile "$owner" os object-lifecycle-policy get -ns "$PROOF_NAMESPACE" -bn "$1" 2>/dev/null |
    jqr '.data.items[] | "\(.target) \(.action) \(."time-amount") \(."time-unit") \(."is-enabled")"' | sort | tr '\n' ';'
}
record "$prod_bucket access" NoPublicAccess "$(bucket_field "$prod_bucket" public-access-type)"
record "$staging_bucket access" NoPublicAccess "$(bucket_field "$staging_bucket" public-access-type)"
record "$prod_bucket versioning" Enabled "$(bucket_field "$prod_bucket" versioning)"
record "$staging_bucket versioning" Disabled "$(bucket_field "$staging_bucket" versioning)"
record "$prod_bucket rules" "multipart-uploads ABORT 7 DAYS true;previous-object-versions DELETE 30 DAYS true;" "$(rules "$prod_bucket")"
record "$staging_bucket rules" "multipart-uploads ABORT 7 DAYS true;" "$(rules "$staging_bucket")"

# --- Each key on its own store, and refused on the other (FR-006, SC-002) -------------------------
ts="$(date -u +%Y%m%dT%H%M%SZ)"
printf 'media proof %s\n' "$ts" >"$work/body"
for which in prod staging; do
  if [[ "$which" == prod ]]; then own="$prod_bucket" other="$staging_bucket"; else own="$staging_bucket" other="$prod_bucket"; fi
  key="proof/$ts-$which.txt"
  allowed "$which key: list $own" "$which" list-objects-v2 --bucket "$own" --max-items 1
  allowed "$which key: put to $own" "$which" put-object --bucket "$own" --key "$key" --body "$work/body"
  allowed "$which key: get from $own" "$which" get-object --bucket "$own" --key "$key" "$work/out"
  allowed "$which key: delete from $own" "$which" delete-object --bucket "$own" --key "$key"

  denied "$which key: list $other" "$which" list-objects-v2 --bucket "$other" --max-items 1
  denied "$which key: get from $other" "$which" get-object --bucket "$other" --key "$key" "$work/out"
  if s3 "$which" put-object --bucket "$other" --key "$key" --body "$work/body" >/dev/null 2>"$work/err"; then
    record "$which key: put to $other" denied ALLOWED
  elif grep -qE "$refused_re" "$work/err"; then
    record "$which key: put to $other" denied denied
  else
    record "$which key: put to $other" denied "error: $(head -c 100 "$work/err" | tr '\n|' '  ')"
  fi
  denied "$which key: delete from $other" "$which" delete-object --bucket "$other" --key "$key"

  # FR-007: no settings change, no public access. Both are no-ops if wrongly allowed.
  # OCI's S3 interface may not offer ACLs at all; NotImplemented is "not offered", also a pass.
  if s3 "$which" put-bucket-acl --bucket "$own" --acl private >/dev/null 2>"$work/err"; then
    record "$which key: set the ACL of $own" "denied or not offered" ALLOWED
  elif grep -qE "$refused_re|NotImplemented" "$work/err"; then
    record "$which key: set the ACL of $own" "denied or not offered" "denied or not offered"
  else
    record "$which key: set the ACL of $own" "denied or not offered" "error: $(head -c 100 "$work/err" | tr '\n|' '  ')"
  fi
done
denied "prod key: change versioning of $prod_bucket (to its current value)" prod put-bucket-versioning --bucket "$prod_bucket" --versioning-configuration Status=Enabled

# --- Prod history: overwrite, delete, restore; deleting a version is refused (FR-007a, FR-008) ----
hkey="proof/$ts-history.txt"
printf 'v1 %s\n' "$ts" >"$work/v1"
printf 'v2 %s\n' "$ts" >"$work/v2"
v1="$(s3 prod put-object --bucket "$prod_bucket" --key "$hkey" --body "$work/v1" --query VersionId --output text 2>/dev/null | tr -d '\r')"
s3 prod put-object --bucket "$prod_bucket" --key "$hkey" --body "$work/v2" >/dev/null 2>&1
allowed "prod key: delete the current file" prod delete-object --bucket "$prod_bucket" --key "$hkey"
kept="$(s3 prod list-object-versions --bucket "$prod_bucket" --prefix "$hkey" 2>/dev/null | jqr '[.Versions // [] | .[]] | length')"
[[ "${kept:-0}" -ge 2 ]] && r=yes || r="no (${kept:-none})"
record "prod: both earlier versions kept after overwrite and delete" yes "$r"
allowed "prod key: restore v1 by copy" prod copy-object --bucket "$prod_bucket" --key "$hkey" --copy-source "$prod_bucket/$hkey?versionId=$v1" --metadata-directive REPLACE
s3 prod get-object --bucket "$prod_bucket" --key "$hkey" "$work/restored" >/dev/null 2>&1
cmp -s "$work/v1" "$work/restored" && r=yes || r=no
record "prod: restored file has v1's content" yes "$r"
denied "prod key: delete previous version v1" prod delete-object --bucket "$prod_bucket" --key "$hkey" --version-id "$v1"
s3 prod delete-object --bucket "$prod_bucket" --key "$hkey" >/dev/null 2>&1 || true

echo "### Media proof (${ts})"
echo
echo "| Case | Expected | Actual | Pass |"
echo "|---|---|---|---|"
printf '%s\n' "${rows[@]}"
echo
echo "The proof's previous versions under proof/ in $prod_bucket expire through the 30-day rule (day-32 check)."
exit "$fail"
