#!/usr/bin/env bash
# Scope proof for one identity (FR-028c, quickstart.md §8). Each case is either an action just
# outside the identity's scope that must be DENIED, or a read inside it that must be ALLOWED.
# No case writes on purpose; a write that unexpectedly succeeds is deleted at once and fails.
#
#   usage: scripts/scope-proof.sh <identity>
#   identity: everyday | everyday-plan | identity | identity-plan | uat | dev-operator | pons | anonymous
#   needs:   OCI CLI with profile $OCI_CLI_PROFILE (default CI), and
#            PROOF_TENANCY, PROOF_NAMESPACE, PROOF_REGION, PROOF_PROD, PROOF_UAT, PROOF_DEV,
#            PROOF_PROD_VAULT (non-secret ids from `terraform output compartment_ids` / `vault_ids`)
# Prints a markdown table; exits non-zero if any case fails.
set -uo pipefail

who="${1:?identity required}"
profile="${OCI_CLI_PROFILE:-CI}"
fail=0
rows=()

oci_() { oci --profile "$profile" "$@"; }

record() { # case expected actual
  local pass="yes"
  [[ "$2" != "$3" ]] && { pass="**NO**"; fail=1; }
  rows+=("| $1 | $2 | $3 | $pass |")
}

# Denied means an authorisation error, not any error: a typo must not count as a pass.
denied() { # description, command...
  local desc="$1"; shift
  local out
  if out="$("$@" 2>&1)"; then
    record "$desc" denied ALLOWED
    return 0
  fi
  if grep -qE 'NotAuthorizedOrNotFound|NotAuthorized|"status": 40[134]|HTTP 40[134]|AccessDenied' <<<"$out"; then
    record "$desc" denied denied
  else
    record "$desc" denied "error: $(head -c 120 <<<"$out" | tr '\n|' '  ')"
  fi
}

allowed() { # description, command...
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then record "$desc" allowed allowed; else record "$desc" allowed DENIED; fi
}

# Creates a 1-minute alarm-wide suppression on dev-dev-down and deletes it (spec 010 research R3).
suppression_roundtrip() { # compartment
  local alarm id from until
  alarm="$(oci_ monitoring alarm list -c "$1" --display-name dev-dev-down --query 'data[0].id' --raw-output)" || return 1
  [[ "$alarm" == ocid1.alarm.* ]] || return 1
  from="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; until="$(date -u -d '+1 minute' +%Y-%m-%dT%H:%M:%SZ)"
  id="$(oci_ monitoring alarm-suppression create     --alarm-suppression-target "{\"targetType\":\"ALARM\",\"alarmId\":\"$alarm\"}" --level ALARM     --display-name scope-proof --description "scope proof; deleted at once"     --time-suppress-from "$from" --time-suppress-until "$until" --query 'data.id' --raw-output)" || return 1
  oci_ monitoring alarm-suppression delete --alarm-suppression-id "$id" --force
}

# A create that must be denied; if it succeeds, delete what it made and record the failure.
denied_user_create() {
  local name="scope-proof-$RANDOM$RANDOM" out id
  if out="$(oci_ iam user create --compartment-id "$PROOF_TENANCY" --name "$name" --description "scope proof; delete" 2>&1)"; then
    id="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["id"])' <<<"$out")"
    oci_ iam user delete --user-id "$id" --force >/dev/null 2>&1 || true
    record "create a user" denied "ALLOWED (deleted $name)"
  elif grep -qE 'NotAuthorizedOrNotFound|NotAuthorized|"status": 40[134]' <<<"$out"; then
    record "create a user" denied denied
  else
    record "create a user" denied "error: $(head -c 120 <<<"$out" | tr '\n|' '  ')"
  fi
}

denied_object_put() { # bucket
  local obj="scope-proof/$RANDOM.txt" out
  if out="$(printf 'scope proof\n' | oci_ os object put -ns "$PROOF_NAMESPACE" -bn "$1" --name "$obj" --file - 2>&1)"; then
    oci_ os object delete -ns "$PROOF_NAMESPACE" -bn "$1" --name "$obj" --force >/dev/null 2>&1 || true
    record "write an object to $1" denied "ALLOWED (deleted)"
  elif grep -qE 'NotAuthorizedOrNotFound|NotAuthorized|"status": 40[134]' <<<"$out"; then
    record "write an object to $1" denied denied
  else
    record "write an object to $1" denied "error: $(head -c 120 <<<"$out" | tr '\n|' '  ')"
  fi
}

list_objects() { oci_ os object list -ns "$PROOF_NAMESPACE" -bn "$1" --limit 1; }
list_instances() { oci_ compute instance list -c "$1" --limit 1; }
# Spec 007 FR-013, spec 008 US3 and spec 009 FR-010: only pons reads the media keys, the R2 backup
# keys and the heartbeat address. Servers
# are covered by spec 006's server-* narrowing (docs/proofs/0006-prod-mysql.md); terra's own CI
# credentials can read prod secrets and are not counted (spec 006 FR-015).
pons_keys_denied() {
  local s
  for s in pons-media-prod-s3 pons-media-staging-s3 pons-r2-backup-prod pons-r2-backup-staging pons-betterstack-heartbeat; do
    denied "read $s contents" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" --secret-name "$s"
  done
}
# Spec 005 cases need the uat vault's OCID (vars.PROOF_UAT_VAULT); they are skipped until it is set.
uat_vault_set() { [[ -n "${PROOF_UAT_VAULT:-}" ]]; }

case "$who" in
  everyday|everyday-plan)
    denied_user_create
    denied "read terraform-state-bootstrap" list_objects terraform-state-bootstrap
    denied "read terraform-state-uat" list_objects terraform-state-uat
    denied "list instances in ai:uat" list_instances "$PROOF_UAT"
    denied "list policies" oci_ iam policy list -c "$PROOF_TENANCY" --limit 1
    allowed "read terraform-state" list_objects terraform-state
    allowed "list instances in ai:prod" list_instances "$PROOF_PROD"
    if [[ "$who" == "everyday-plan" ]]; then denied_object_put terraform-state; fi
    # spec 001 FR-011 as amended by spec 005: global reads the uat vault; the plan credential never
    # reads a secret's contents there.
    if uat_vault_set; then
      allowed "read uat-vault" oci_ kms management vault get --vault-id "$PROOF_UAT_VAULT"
      if [[ "$who" == "everyday-plan" ]]; then
        denied "read server-uat-tunnel-token contents" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_UAT_VAULT" --secret-name server-uat-tunnel-token
      fi
    fi
    ;;
  identity)
    denied "read terraform-state" list_objects terraform-state
    denied "read terraform-state-uat" list_objects terraform-state-uat
    allowed "read terraform-state-bootstrap" list_objects terraform-state-bootstrap
    allowed "list users" oci_ iam user list -c "$PROOF_TENANCY" --limit 1
    ;;
  identity-plan)
    denied_user_create
    denied_object_put terraform-state-bootstrap
    denied "read terraform-state" list_objects terraform-state
    allowed "list users" oci_ iam user list -c "$PROOF_TENANCY" --limit 1
    allowed "read terraform-state-bootstrap" list_objects terraform-state-bootstrap
    ;;
  uat)
    denied_user_create
    denied "read terraform-state" list_objects terraform-state
    denied "read terraform-state-bootstrap" list_objects terraform-state-bootstrap
    denied "list instances in ai:prod" list_instances "$PROOF_PROD"
    allowed "read terraform-state-uat" list_objects terraform-state-uat
    allowed "list instances in ai:uat" list_instances "$PROOF_UAT"
    # Narrowed to a run (spec 005 research R3): network yes; vault, keys and secret contents no.
    # Reading the vault stands in for deleting it: no case writes on purpose.
    allowed "list VCNs in ai:uat" oci_ network vcn list -c "$PROOF_UAT" --limit 1
    allowed "list secret metadata in ai:uat" oci_ vault secret list -c "$PROOF_UAT" --limit 1
    if uat_vault_set; then
      denied "read uat-vault (no vault rights, so no deletion)" oci_ kms management vault get --vault-id "$PROOF_UAT_VAULT"
      denied "read server-uat-tunnel-token contents" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_UAT_VAULT" --secret-name server-uat-tunnel-token
      denied "read uat pons-access-ci contents" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_UAT_VAULT" --secret-name pons-access-ci
    fi
    pons_keys_denied
    ;;
  dev-operator)
    denied "list instances in ai:prod" list_instances "$PROOF_PROD"
    denied "read terraform-state" list_objects terraform-state
    denied "list vaults in ai:dev" oci_ kms management vault list -c "$PROOF_DEV" --limit 1
    allowed "list instances in ai:dev" list_instances "$PROOF_DEV"
    # Spec 010 research R3: dev alarms only, to set and clear the down-alarm suppression. The write
    # is proved for real: a 1-minute suppression on dev-dev-down, created then deleted at once.
    allowed "list alarms in ai:dev" oci_ monitoring alarm list -c "$PROOF_DEV" --limit 1
    allowed "create and delete a suppression on dev-dev-down" suppression_roundtrip "$PROOF_DEV"
    denied "list alarms in ai:prod" oci_ monitoring alarm list -c "$PROOF_PROD" --limit 1
    denied "list instances in ai:uat" list_instances "$PROOF_UAT"
    denied "list secret metadata in ai:dev" oci_ vault secret list -c "$PROOF_DEV" --limit 1
    pons_keys_denied
    ;;
  pons)
    denied "read a secret not granted (server-*)" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" --secret-name server-proof-not-granted
    denied "read terraform-state" list_objects terraform-state
    allowed "read pons-media-prod-s3 (value discarded)" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" --secret-name pons-media-prod-s3
    allowed "read pons-r2-backup-prod (value discarded)" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" --secret-name pons-r2-backup-prod
    allowed "read pons-betterstack-heartbeat (value discarded)" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" --secret-name pons-betterstack-heartbeat
    allowed "list instances in ai:prod" list_instances "$PROOF_PROD"
    # The uat-ci Access token (spec 005 research R1, R3); exists once global's uat.tf is applied.
    if uat_vault_set; then
      allowed "read uat pons-access-ci (value discarded)" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_UAT_VAULT" --secret-name pons-access-ci
      denied "read server-uat-tunnel-token" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_UAT_VAULT" --secret-name server-uat-tunnel-token
    fi
    ;;
  anonymous)
    # The state stores (spec 001) and the media stores (spec 007 FR-002, SC-003).
    for b in terraform-state terraform-state-bootstrap terraform-state-uat ai-media-prod ai-media-staging; do
      code="$(curl -s -o /dev/null -w '%{http_code}' "https://objectstorage.${PROOF_REGION}.oraclecloud.com/n/${PROOF_NAMESPACE}/b/${b}/o/")"
      if [[ "$code" =~ ^40[134]$ ]]; then record "anonymous list $b" denied denied; else record "anonymous list $b" denied "HTTP $code"; fi
    done
    ;;
  *)
    echo "unknown identity: $who" >&2
    exit 2
    ;;
esac

echo "### Scope proof: ${who}"
echo
echo "| Case | Expected | Actual | Pass |"
echo "|---|---|---|---|"
printf '%s\n' "${rows[@]}"
exit "$fail"
