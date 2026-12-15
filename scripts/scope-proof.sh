#!/usr/bin/env bash
# Scope proof for one identity (FR-028c, quickstart.md §8). Each case is either an action just
# outside the identity's scope that must be DENIED, or a read inside it that must be ALLOWED.
# No case writes on purpose; a write that unexpectedly succeeds is deleted at once and fails. One
# attempt would change nothing even if allowed: renaming dev-dev to the name it has (spec 011).
#
#   usage: scripts/scope-proof.sh <identity>
#   identity: everyday | everyday-plan | identity | identity-plan | uat | dev-operator | pons | pons-uat-dev |
#             anonymous
#   needs:   OCI CLI with profile $OCI_CLI_PROFILE (default CI), and
#            PROOF_TENANCY, PROOF_NAMESPACE, PROOF_REGION, PROOF_PROD, PROOF_UAT, PROOF_DEV,
#            PROOF_PROD_VAULT (non-secret ids from `terraform output compartment_ids` / `vault_ids`)
#            pons and pons-uat-dev run on the owner's laptop and also need PROOF_UAT_VAULT,
#            PROOF_DEV_VAULT and PROOF_OWNER_PROFILE (the owner's OCI CLI profile): for them a refusal
#            counts only if the owner can run the same command
#            (specs/011-split-pons-credentials/contracts/scope-proof.md).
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

# OCI gives one error for "refused" and "does not exist", so a refusal proves something only when the
# same command works for the owner (spec 011 FR-010). Output is discarded: it may hold a secret. Only
# 403 and 404 count: a 401 is a broken profile, not a refusal.
denied_existing() { # description, oci arguments...
  local desc="$1"; shift
  local out
  if ! oci --profile "$PROOF_OWNER_PROFILE" "$@" >/dev/null 2>&1; then
    record "$desc" denied "error: the owner cannot run it either (target missing?)"
    return 0
  fi
  if oci_ "$@" >/dev/null 2>&1; then
    record "$desc" denied ALLOWED
    return 0
  fi
  out="$(oci_ "$@" 2>&1 >/dev/null)" || true
  if grep -qE 'NotAuthorizedOrNotFound|"status": 40[34]' <<<"$out"; then
    record "$desc" denied denied
  else
    record "$desc" denied "error: $(head -c 120 <<<"$out" | tr '\n|' '  ')"
  fi
}

# Passes when the command's output matches the pattern. For values that are not secret.
shows() { # description, pattern, command...
  local desc="$1" pattern="$2"; shift 2
  local out
  if ! out="$("$@" 2>/dev/null)"; then record "$desc" allowed DENIED
  elif grep -qE "$pattern" <<<"$out"; then record "$desc" allowed allowed
  else record "$desc" allowed "not as expected"; fi
}

allowed() { # description, command...
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then record "$desc" allowed allowed; else record "$desc" allowed DENIED; fi
}

# While dev is stopped, dev-power.sh keeps a standing suppression on dev-dev-down and OCI allows one per
# alarm, so a second cannot be created. The proof never removes the standing one: it records the case as
# not run. Start dev to run it. A list that fails is a failed case.
prove_suppression() { # compartment
  local desc="create and delete a suppression on dev-dev-down" alarm standing
  alarm="$(oci_ monitoring alarm list -c "$1" --display-name dev-dev-down --query 'data[0].id' --raw-output)" || alarm=""
  if [[ "$alarm" != ocid1.alarm.* ]] ||
    ! standing="$(oci_ monitoring alarm-suppression-collection list-alarm-suppressions --alarm-id "$alarm" --level ALARM \
      --query "length(data.items[?\"lifecycle-state\"=='ACTIVE'])" --raw-output)"; then
    record "$desc" allowed "error: could not read dev-dev-down's suppressions"
  elif [[ "${standing:-0}" == 0 ]]; then
    allowed "$desc" suppression_roundtrip "$1"
  else
    rows+=("| $desc | allowed | not run: dev is stopped and its standing suppression is in place | n/a |")
  fi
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
# Every production secret pons may read: the default of pons_secret_names in bootstrap/variables.tf
# (scripts/tests/scope-proof-pons.test.sh compares the two).
pons_prod_secrets=(
  pons-media-prod-s3
  pons-media-staging-s3
  pons-r2-backup-prod
  pons-r2-backup-staging
  pons-access-ci
  pons-mysql-admin
  pons-betterstack-heartbeat
  pons-alert-mail-smtp
  pons-betterstack-backup-mysql-prod
  pons-betterstack-backup-mysql-staging
  pons-betterstack-backup-postgres-prod
  pons-betterstack-backup-postgres-staging
  pons-betterstack-settings-export
  pons-betterstack-restore-drill
  pons-registry-fetch
)
# Spec 007 FR-013, spec 008 US3, spec 009 FR-010, spec 012 FR-009 and spec 013 FR-010: only pons's production identity reads these. Servers
# are covered by spec 006's server-* narrowing (docs/proofs/0006-prod-mysql.md); terra's own CI
# credentials can read prod secrets and are not counted (spec 006 FR-015).
pons_keys_denied() {
  local s
  for s in "${pons_prod_secrets[@]}"; do
    denied "read $s contents" oci_ secrets secret-bundle get-secret-bundle-by-name --vault-id "$PROOF_PROD_VAULT" --secret-name "$s"
  done
}

# --- The two pons identities (spec 011) -----------------------------------------------------------

pons_prepare() {
  local v
  for v in PROOF_OWNER_PROFILE PROOF_NAMESPACE PROOF_PROD PROOF_UAT PROOF_DEV PROOF_PROD_VAULT PROOF_UAT_VAULT PROOF_DEV_VAULT; do
    if [[ -z "${!v:-}" ]]; then echo "$v is required for $who" >&2; exit 2; fi
  done
  if [[ "$PROOF_OWNER_PROFILE" == "$profile" ]]; then
    echo "OCI_CLI_PROFILE must be $who's profile, not the owner's" >&2; exit 2
  fi
  # dev's server, found as the owner so a refused identity can still be offered its ids.
  dev_instance="$(oci --profile "$PROOF_OWNER_PROFILE" compute instance list -c "$PROOF_DEV" --display-name dev-dev \
    --query "data[?\"lifecycle-state\"!='TERMINATED'] | [0].id" --raw-output)" || dev_instance=""
  dev_vnic="$(oci --profile "$PROOF_OWNER_PROFILE" compute instance list-vnics --instance-id "$dev_instance" \
    --query 'data[0].id' --raw-output)" || dev_vnic=""
  if [[ -z "$dev_instance" || -z "$dev_vnic" ]]; then
    echo "Could not find dev-dev and its network interface with profile $PROOF_OWNER_PROFILE" >&2; exit 2
  fi
}

pons_secret() { # allowed|denied, environment, vault, secret
  local args=(secrets secret-bundle get-secret-bundle-by-name --vault-id "$3" --secret-name "$4")
  if [[ "$1" == allowed ]]; then allowed "read $4 ($2)" oci_ "${args[@]}"; else denied_existing "read $4 ($2)" "${args[@]}"; fi
}

pons_inventory() { # allowed|denied, environment, compartment
  local instances=(compute instance list -c "$3" --limit 1) vcns=(network vcn list -c "$3" --limit 1)
  if [[ "$1" == allowed ]]; then
    allowed "list instances in ai:$2" oci_ "${instances[@]}"
    allowed "list VCNs in ai:$2" oci_ "${vcns[@]}"
  else
    denied_existing "list instances in ai:$2" "${instances[@]}"
    denied_existing "list VCNs in ai:$2" "${vcns[@]}"
  fi
}

# What neither pons identity may reach: the servers' tunnel tokens and terra's state.
pons_common_denials() {
  local b
  pons_secret denied prod "$PROOF_PROD_VAULT" server-app-tunnel-token
  pons_secret denied uat "$PROOF_UAT_VAULT" server-uat-tunnel-token
  pons_secret denied dev "$PROOF_DEV_VAULT" server-dev-tunnel-token
  for b in terraform-state terraform-state-bootstrap terraform-state-uat; do
    denied_existing "list objects in $b " os object list -ns "$PROOF_NAMESPACE" -bn "$b" --limit 1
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
    prove_suppression "$PROOF_DEV"
    denied "list alarms in ai:prod" oci_ monitoring alarm list -c "$PROOF_PROD" --limit 1
    denied "list instances in ai:uat" list_instances "$PROOF_UAT"
    denied "list secret metadata in ai:dev" oci_ vault secret list -c "$PROOF_DEV" --limit 1
    pons_keys_denied
    ;;
  pons)
    pons_prepare
    for s in "${pons_prod_secrets[@]}"; do pons_secret allowed prod "$PROOF_PROD_VAULT" "$s"; done
    pons_inventory allowed prod "$PROOF_PROD"
    pons_inventory denied uat "$PROOF_UAT"
    pons_inventory denied dev "$PROOF_DEV"
    denied_existing "read dev-dev (tags)" compute instance get --instance-id "$dev_instance"
    denied_existing "read dev-dev's network interface (address)" network vnic get --vnic-id "$dev_vnic"
    pons_secret denied uat "$PROOF_UAT_VAULT" pons-access-ci
    pons_secret denied dev "$PROOF_DEV_VAULT" pons-access-ci
    pons_common_denials
    ;;
  pons-uat-dev)
    pons_prepare
    for s in "${pons_prod_secrets[@]}"; do pons_secret denied prod "$PROOF_PROD_VAULT" "$s"; done
    pons_inventory denied prod "$PROOF_PROD"
    pons_inventory allowed uat "$PROOF_UAT"
    pons_inventory allowed dev "$PROOF_DEV"
    # What the inventory needs to reach a server (FR-003); works while dev is stopped.
    shows "read dev-dev's tags" '^dev,dev,terra$' oci_ compute instance get --instance-id "$dev_instance" \
      --query "data.\"freeform-tags\".[env, role, managed_by] | join(',', @)" --raw-output
    allowed "list dev-dev's network interfaces" oci_ compute instance list-vnics --instance-id "$dev_instance"
    shows "read dev-dev's private address" '^10\.30\.1\.[0-9]+$' oci_ network vnic get --vnic-id "$dev_vnic" \
      --query 'data."private-ip"' --raw-output
    pons_secret allowed uat "$PROOF_UAT_VAULT" pons-access-ci
    pons_secret allowed dev "$PROOF_DEV_VAULT" pons-access-ci
    pons_common_denials
    # The target exists: its tags were read above. Never run as the owner, so nothing is written.
    denied "rename dev-dev to its own name" oci_ compute instance update --instance-id "$dev_instance" --display-name dev-dev --force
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
