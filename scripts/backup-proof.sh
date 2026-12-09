#!/usr/bin/env bash
# Owner-run proof of the R2 backup stores (spec 008 FR-021; research R11; quickstart §4).
# Run from the owner's laptop after the global apply; paste the table into
# docs/proofs/0008-r2-backups-pages.md.
#
#   usage: PONS_PROFILE=<pons> scripts/backup-proof.sh
#   needs: OCI CLI, aws CLI v2, jq, curl, base64; and in the environment:
#     PROOF_PROD_VAULT           prod vault OCID (holds pons-r2-backup-prod / -staging)
#     CLOUDFLARE_ACCOUNT_ID      the account
#     CLOUDFLARE_R2_READ_TOKEN   the read-only global-plan token (R2 read: rules read back)
#     CLOUDFLARE_TOKENS_READ_TOKEN  the bootstrap-plan token (Account API Tokens Read: policies)
#
# No person sees a key: both S3 keys are read from the prod vault with pons's profile into shell
# variables only. They are never echoed, never written to disk, passed to each `aws` call through
# that call's environment, and unset on exit. The two Cloudflare read tokens are passed to curl
# through stdin, never on a command line. Everything printed is a case and its result.
#
# Calls that would change something if wrongly allowed are chosen to change nothing: deleting a
# CORS policy the stores do not have, and creating a throwaway bucket that is deleted at once.
#
# The prod lock makes the prod test objects undeletable for 30 days; they expire with the rest
# (day-31 check). Each store keeps proof/expiry-<date>.txt for the day-8 and day-31 checks.
set -uo pipefail

: "${PONS_PROFILE:?PONS_PROFILE (the pons OCI CLI profile) is required}"
: "${PROOF_PROD_VAULT:?}" "${CLOUDFLARE_ACCOUNT_ID:?}" "${CLOUDFLARE_R2_READ_TOKEN:?}" "${CLOUDFLARE_TOKENS_READ_TOKEN:?}"

prod_bucket="ai-backups-prod"
staging_bucket="ai-backups-staging"
endpoint="https://${CLOUDFLARE_ACCOUNT_ID}.r2.cloudflarestorage.com"
api="https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}"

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

# jq on Windows ends lines with CRLF; strip it so values compare and keys sign correctly.
jqr() { jq -r "$@" | tr -d '\r'; }

# cf <token-var-name> <path>: a GET on the Cloudflare API, the token read from the named variable
# and sent through stdin.
cf() {
  local token="${!1}"
  printf 'header = "Authorization: Bearer %s"\n' "$token" |
    curl --silent --show-error --max-time 60 --config - "${api}$2"
}

# R2's S3 interface: region "auto", checksums only when required. No credentials in this file.
cat >"$work/aws-config" <<'EOF'
[default]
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
    aws --endpoint-url "$endpoint" --region auto s3api "$@"
}

# Denied means the server refused, never any other error, so a typo or an outage is not a pass.
refused_re='AccessDenied|Forbidden|Unauthorized|\(403\)|\(401\)'
locked_re='ObjectLockedByBucketPolicy|\(409\)|Conflict'

allowed() { # description, s3 args...
  local desc="$1"; shift
  if s3 "$@" >/dev/null 2>"$work/err"; then record "$desc" allowed allowed; else record "$desc" allowed "DENIED: $(head -c 100 "$work/err" | tr '\n|' '  ')"; fi
}

refused() { # expected-label, regex, description, s3 args...
  local label="$1" re="$2" desc="$3"; shift 3
  if s3 "$@" >/dev/null 2>"$work/err"; then
    record "$desc" "$label" ALLOWED
  elif grep -qE "$re" "$work/err"; then
    record "$desc" "$label" "$label"
  else
    record "$desc" "$label" "error: $(head -c 100 "$work/err" | tr '\n|' '  ')"
  fi
}

# --- Keys: read from the vault with pons's profile (FR-010) ---------------------------------------
read_secret() { # name -> the decoded JSON on stdout, captured by the caller, never shown
  oci --profile "$PONS_PROFILE" secrets secret-bundle get-secret-bundle-by-name \
    --vault-id "$PROOF_PROD_VAULT" --secret-name "$1" \
    --query 'data."secret-bundle-content".content' --raw-output | tr -d '\r' | base64 -d # \r: Windows CLI
}

if ! prod_json="$(read_secret pons-r2-backup-prod)" || ! staging_json="$(read_secret pons-r2-backup-staging)"; then
  echo "Could not read the R2 backup secrets with profile $PONS_PROFILE." >&2
  exit 2
fi
prod_id="$(printf '%s' "$prod_json" | jqr .access_key_id)"
prod_secret="$(printf '%s' "$prod_json" | jqr .secret_access_key)"
staging_id="$(printf '%s' "$staging_json" | jqr .access_key_id)"
staging_secret="$(printf '%s' "$staging_json" | jqr .secret_access_key)"

# Each secret names its own bucket and the endpoint (FR-010); only field names are printed.
for pair in "pons-r2-backup-prod:$prod_bucket:$prod_json" "pons-r2-backup-staging:$staging_bucket:$staging_json"; do
  name="${pair%%:*}" rest="${pair#*:}"
  bucket="${rest%%:*}" json="${rest#*:}"
  [[ "$(printf '%s' "$json" | jqr .bucket)" == "$bucket" ]] && r=yes || r=no
  record "$name names bucket $bucket" yes "$r"
  [[ "$(printf '%s' "$json" | jqr .endpoint)" == "$endpoint" ]] && r=yes || r=no
  record "$name names the R2 endpoint" yes "$r"
done
unset prod_json staging_json json

# --- Rules read back with the read-only token (FR-002 to FR-004, FR-009) ---------------------------
lifecycle() { # bucket -> "id enabled prefix delete-age abort-age"
  cf CLOUDFLARE_R2_READ_TOKEN "/r2/buckets/$1/lifecycle" |
    jqr '[.result.rules[] | "\(.id) \(.enabled) [\(.conditions.prefix)] \(.deleteObjectsTransition.condition.maxAge) \(.abortMultipartUploadsTransition.condition.maxAge)"] | join(";")'
}
lock() { # bucket -> "id enabled prefix type seconds", or "none"
  cf CLOUDFLARE_R2_READ_TOKEN "/r2/buckets/$1/lock" |
    jqr '[.result.rules[]? | "\(.id) \(.enabled) [\(.prefix // "")] \(.condition.type) \(.condition.maxAgeSeconds)"] | if length == 0 then "none" else join(";") end'
}
r2dev() { # bucket -> true/false
  cf CLOUDFLARE_R2_READ_TOKEN "/r2/buckets/$1/domains/managed" | jqr '.result.enabled'
}
record "$prod_bucket lifecycle" "expire true [] 2592000 604800" "$(lifecycle "$prod_bucket")"
record "$staging_bucket lifecycle" "expire true [] 604800 604800" "$(lifecycle "$staging_bucket")"
record "$prod_bucket lock" "retain true [] Age 2592000" "$(lock "$prod_bucket")"
record "$staging_bucket lock" none "$(lock "$staging_bucket")"
record "$prod_bucket r2.dev URL" false "$(r2dev "$prod_bucket")"
record "$staging_bucket r2.dev URL" false "$(r2dev "$staging_bucket")"

# --- Each token's policy: only object rights on its own bucket (spec US2 scenario 3) ---------------
policy() { # token name -> "group|resource" per policy
  cf CLOUDFLARE_TOKENS_READ_TOKEN "/tokens?per_page=50" |
    jqr --arg n "$1" '[.result[] | select(.name == $n) | .policies[] | "\([.permission_groups[].name] | join(","))|\(.resources | keys | join(","))"] | join(";")'
}
for which in prod staging; do
  record "token terra-r2-backup-$which policy" \
    "Workers R2 Storage Bucket Item Write|com.cloudflare.edge.r2.bucket.${CLOUDFLARE_ACCOUNT_ID}_default_ai-backups-$which" \
    "$(policy "terra-r2-backup-$which")"
done

# --- Each key on its own store, and refused on the other (FR-007, SC-002) -------------------------
ts="$(date -u +%Y%m%dT%H%M%SZ)"
day="$(date -u +%Y-%m-%d)"
printf 'backup proof %s\n' "$ts" >"$work/body"
for which in prod staging; do
  if [[ "$which" == prod ]]; then own="$prod_bucket" other="$staging_bucket"; else own="$staging_bucket" other="$prod_bucket"; fi
  key="proof/$ts-$which.txt"
  allowed "$which key: put to $own" "$which" put-object --bucket "$own" --key "$key" --body "$work/body"
  allowed "$which key: get from $own" "$which" get-object --bucket "$own" --key "$key" "$work/out"
  allowed "$which key: list $own" "$which" list-objects-v2 --bucket "$own" --max-items 1
  allowed "$which key: put the expiry marker in $own" "$which" put-object --bucket "$own" --key "proof/expiry-$day.txt" --body "$work/body"

  refused denied "$refused_re" "$which key: list $other" "$which" list-objects-v2 --bucket "$other" --max-items 1
  refused denied "$refused_re" "$which key: get from $other" "$which" get-object --bucket "$other" --key "$key" "$work/out"
  refused denied "$refused_re" "$which key: put to $other" "$which" put-object --bucket "$other" --key "$key" --body "$work/body"
  refused denied "$refused_re" "$which key: delete from $other" "$which" delete-object --bucket "$other" --key "$key"

  # FR-008: no bucket configuration and no account-level bucket rights (no-ops if wrongly allowed).
  refused denied "$refused_re" "$which key: delete the CORS policy of $own" "$which" delete-bucket-cors --bucket "$own"
  probe="ai-backups-proof-${ts,,}"
  if s3 "$which" create-bucket --bucket "$probe" >/dev/null 2>"$work/err"; then
    record "$which key: create a bucket" denied ALLOWED
    s3 "$which" delete-bucket --bucket "$probe" >/dev/null 2>&1 || true
  elif grep -qE "$refused_re" "$work/err"; then
    record "$which key: create a bucket" denied denied
  else
    record "$which key: create a bucket" denied "error: $(head -c 100 "$work/err" | tr '\n|' '  ')"
  fi
done

# --- The prod lock (FR-009) and staging's lack of one ---------------------------------------------
refused locked "$locked_re" "prod key: overwrite a locked prod backup" prod put-object --bucket "$prod_bucket" --key "proof/$ts-prod.txt" --body "$work/body"
refused locked "$locked_re" "prod key: delete a locked prod backup" prod delete-object --bucket "$prod_bucket" --key "proof/$ts-prod.txt"
allowed "staging key: delete a staging backup" staging delete-object --bucket "$staging_bucket" --key "proof/$ts-staging.txt"

# --- Nobody without a key reads either store (FR-002, SC-003) -------------------------------------
for b in "$prod_bucket" "$staging_bucket"; do
  code="$(curl --silent --output /dev/null --write-out '%{http_code}' --max-time 30 "$endpoint/$b?list-type=2")"
  [[ "$code" == 400 || "$code" == 401 || "$code" == 403 ]] && r=refused || r="HTTP $code"
  record "anonymous list of $b" refused "$r"
done

echo "### Backup proof (${ts})"
echo
echo "| Case | Expected | Actual | Pass |"
echo "|---|---|---|---|"
printf '%s\n' "${rows[@]}"
echo
echo "proof/expiry-$day.txt stays in both stores: gone from $staging_bucket by day 8 and from $prod_bucket by day 31 (32 at the latest)."
exit "$fail"
