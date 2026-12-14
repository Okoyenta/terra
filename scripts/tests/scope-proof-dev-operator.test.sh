#!/usr/bin/env bash
# Table test of the dev-operator suppression case in scripts/scope-proof.sh, and of the workflow that
# runs the script. No cloud: `oci` is a stub on PATH.
#   usage: bash scripts/tests/scope-proof-dev-operator.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here/../.."
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT

# STUB_MODE: running (no suppression) | stopped (a standing one; a second is refused) | refused (no
# right to create) | unlisted (the list fails)
cat >"$stubs/oci" <<'STUB'
#!/usr/bin/env bash
args="$*"
refuse() { echo '{"status": 404, "code": "NotAuthorizedOrNotFound"}' >&2; exit 1; }
case "$args" in
  *"alarm list -c cmp-dev"*data*) echo "ocid1.alarm.mock" ;;
  *"alarm list -c cmp-dev"*|*"instance list -c cmp-dev"*) echo '{"data":[]}' ;;
  *list-alarm-suppressions*)
    case "$STUB_MODE" in unlisted) refuse ;; stopped) echo 1 ;; *) ;; esac ;;
  *"alarm-suppression create"*)
    echo create >>"$STUB_DIR/calls"
    case "$STUB_MODE" in running) echo "ocid1.suppression.mock" ;; *) refuse ;; esac ;;
  *"alarm-suppression delete"*) echo "delete $args" >>"$STUB_DIR/calls" ;;
  *) refuse ;;
esac
STUB
chmod +x "$stubs/oci"

fail=0
expect() { # mode, expected exit, text the suppression row must hold, expected create/delete calls
  local out code=0 calls
  : >"$stubs/calls"
  out="$(PATH="$stubs:$PATH" STUB_MODE="$1" STUB_DIR="$stubs" PROOF_NAMESPACE=ns PROOF_PROD=cmp-prod \
    PROOF_UAT=cmp-uat PROOF_DEV=cmp-dev PROOF_PROD_VAULT=vault-prod \
    bash "$root/scripts/scope-proof.sh" dev-operator 2>&1)" || code=$?
  calls="$(wc -l <"$stubs/calls" | tr -d ' ')"
  if [[ "$code" != "$2" ]] || ! grep -F "create and delete a suppression" <<<"$out" | grep -qF "$3" || [[ "$calls" != "$4" ]]; then
    echo "FAIL: mode $1: exit $code (expected $2), $calls calls (expected $4)"; echo "$out"; fail=1
  fi
}
expect running 0 "| allowed | allowed | yes |" 2
expect stopped 0 "not run: dev is stopped" 0
expect refused 1 "**NO**" 1
expect unlisted 1 "**NO**" 0

# Piping into tee hides the script's exit code unless the shell is named bash (which adds pipefail).
if ! tr -d '\r' <"$root/.github/workflows/scope-proof.yml" | grep -qE '^        shell: bash$'; then
  echo "FAIL: scope-proof.yml must set defaults.run.shell: bash, or a failed case leaves the job green"; fail=1
fi

[[ "$fail" == 0 ]] && echo "scope-proof-dev-operator: ok"
exit "$fail"
