#!/usr/bin/env bash
# Table test of the two pons identities in scripts/scope-proof.sh (spec 011 research R6). No cloud:
# `oci` is a stub on PATH. Checks that the designed rights pass, that a leak, a missing right, a target
# that does not exist or a non-authorisation error fails the proof, and that no secret is printed.
#   usage: bash scripts/tests/scope-proof-pons.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/../.."
script="$root/scripts/scope-proof.sh"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT

# STUB_MODE: good | leak (everything allowed) | refuse (everything refused) | missing (the owner cannot
# read server-dev-tunnel-token: it does not exist) | weird (refusals are another error) | unauth (401:
# a broken profile) | notags | noaddress
cat >"$stubs/oci" <<'STUB'
#!/usr/bin/env bash
who="$2" mode="${STUB_MODE:?}" args="$*"
refuse() {
  case "$mode" in
    weird) echo "ServiceError: connection reset" >&2 ;;
    unauth) echo '{"status": 401, "code": "NotAuthenticated"}' >&2 ;;
    *) echo '{"status": 404, "code": "NotAuthorizedOrNotFound"}' >&2 ;;
  esac
  exit 1
}
env_of="none"
case "$args" in
  *cmp-prod*|*vault-prod*) env_of=prod ;;
  *cmp-uat*|*vault-uat*) env_of=uat ;;
  *cmp-dev*|*vault-dev*|*inst-dev*|*vnic-dev*) env_of=dev ;;
esac
ok=no
case "$who:$env_of" in pons:prod|pons-uat-dev:uat|pons-uat-dev:dev) ok=yes ;; esac
case "$args" in *server-*-tunnel-token*|*"os object list"*|*"instance update"*) ok=no ;; esac
[[ "$mode" == leak ]] && ok=yes
[[ "$mode" == refuse ]] && ok=no
if [[ "$who" == owner ]]; then
  ok=yes
  [[ "$args" == *"instance update"* ]] && { echo "the owner must never write" >>"$STUB_DIR/owner-wrote"; }
  [[ "$mode" == missing && "$args" == *server-dev-tunnel-token* ]] && refuse
fi
[[ "$ok" == yes ]] || refuse
case "$args" in
  *get-secret-bundle-by-name*) echo "FAKE-SECRET-VALUE" ;;
  *"instance list "*dev-dev*) echo "inst-dev" ;;
  *"instance list-vnics"*".id"*) echo "vnic-dev" ;;
  *"instance get"*freeform-tags*) if [[ "$mode" == notags ]]; then echo "null"; else echo "dev,dev,terra"; fi ;;
  *"vnic get"*private-ip*) if [[ "$mode" == noaddress ]]; then echo ""; else echo "10.30.1.15"; fi ;;
  *) echo '{"data":[]}' ;;
esac
STUB
chmod +x "$stubs/oci"

run() { # mode, identity; prints the output, returns the script's exit code
  PATH="$stubs:$PATH" STUB_MODE="$1" STUB_DIR="$stubs" OCI_CLI_PROFILE="$2" PROOF_OWNER_PROFILE=owner \
    PROOF_NAMESPACE=ns PROOF_PROD=cmp-prod PROOF_UAT=cmp-uat PROOF_DEV=cmp-dev \
    PROOF_PROD_VAULT=vault-prod PROOF_UAT_VAULT=vault-uat PROOF_DEV_VAULT=vault-dev \
    bash "$script" "$2" 2>&1
}

fail=0
expect() { # mode, identity, expected exit, [a row that must be a NO]
  local out code=0
  out="$(run "$1" "$2")" || code=$?
  if [[ "$code" != "$3" ]]; then
    echo "FAIL: $2 in mode $1 exited $code, expected $3"; echo "$out"; fail=1
  fi
  if [[ -n "${4:-}" ]] && ! grep -F "$4" <<<"$out" | grep -qF '**NO**'; then
    echo "FAIL: $2 in mode $1 did not fail the row '$4'"; echo "$out"; fail=1
  fi
  if grep -qF FAKE-SECRET-VALUE <<<"$out"; then echo "FAIL: $2 in mode $1 printed a secret"; fail=1; fi
}

for id in pons pons-uat-dev; do
  expect good "$id" 0
  expect missing "$id" 1 "read server-dev-tunnel-token (dev)"
  expect weird "$id" 1 "list objects in terraform-state "
  expect unauth "$id" 1 "list objects in terraform-state "
done
expect leak pons 1 "list instances in ai:uat"
expect leak pons 1 "read pons-access-ci (dev)"
expect leak pons-uat-dev 1 "read pons-mysql-admin (prod)"
expect leak pons-uat-dev 1 "list instances in ai:prod"
expect leak pons-uat-dev 1 "rename dev-dev to its own name"
expect refuse pons 1 "read pons-mysql-admin (prod)"
expect refuse pons-uat-dev 1 "read pons-access-ci (uat)"
expect notags pons-uat-dev 1 "dev-dev's tags"
expect noaddress pons-uat-dev 1 "dev-dev's private address"

if [[ -e "$stubs/owner-wrote" ]]; then echo "FAIL: the owner's profile ran a write"; fail=1; fi

# A missing id, or the owner's profile used as the tested one, stops before any case.
code=0; PATH="$stubs:$PATH" STUB_MODE=good STUB_DIR="$stubs" PROOF_NAMESPACE=ns bash "$script" pons >/dev/null 2>&1 || code=$?
[[ "$code" == 2 ]] || { echo "FAIL: missing ids exited $code, expected 2"; fail=1; }
code=0; PATH="$stubs:$PATH" STUB_MODE=good STUB_DIR="$stubs" OCI_CLI_PROFILE=owner PROOF_OWNER_PROFILE=owner \
  PROOF_NAMESPACE=ns PROOF_PROD=cmp-prod PROOF_UAT=cmp-uat PROOF_DEV=cmp-dev PROOF_PROD_VAULT=vault-prod \
  PROOF_UAT_VAULT=vault-uat PROOF_DEV_VAULT=vault-dev bash "$script" pons >/dev/null 2>&1 || code=$?
[[ "$code" == 2 ]] || { echo "FAIL: testing the owner's own profile exited $code, expected 2"; fail=1; }

# The proof's list of production secrets is bootstrap's, so a secret added later is always proved.
granted="$(awk '/^variable "pons_secret_names"/{v=1} v && /default *= *\[/{d=1; next} d && /\]/{exit} d' "$root/bootstrap/variables.tf" |
  grep -oE '"pons-[a-z0-9-]+"' | tr -d '"' | sort)"
proved="$(awk '/^pons_prod_secrets=\(/{p=1; next} p && /^\)/{exit} p' "$script" | grep -oE 'pons-[a-z0-9-]+' | sort)"
if [[ -z "$granted" || "$granted" != "$proved" ]]; then
  echo "FAIL: pons_prod_secrets in scope-proof.sh differs from pons_secret_names in bootstrap/variables.tf"
  diff <(echo "$granted") <(echo "$proved") || true
  fail=1
fi

[[ "$fail" == 0 ]] && echo "scope-proof-pons: ok"
exit "$fail"
