#!/usr/bin/env bash
# Test of scripts/registry-proof.sh with `oci`, `crane` and `ssh` as stubs (spec 015 FR-024: no
# credential value may be printed). Checks that no token reaches a command-line argument or the output,
# that the temporary crane configs are removed, and that the table and exit code follow the results.
# No cloud. Every token below is made up.
#   usage: bash scripts/tests/registry-proof.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
proof="$root/scripts/registry-proof.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/stubs" "$work/tmp"

cat > "$work/stubs/oci" <<'STUB'
#!/usr/bin/env bash
echo "oci $*" >> "$STUB_LOG"
case "$*" in
  *"--secret-name registry-publish"*) tok=FAKE-PUBLISH; [[ "$*" == *PREVIOUS* ]] && tok=FAKE-OLD-PUBLISH
    printf '{"registry":"ocir.mock","username":"mockns/registry-publish","token":"%s","repository_prefix":"mockns/fabrica/"}' "$tok" | base64 | tr -d '\n' ;;
  *"--secret-name pons-registry-fetch"*) tok=FAKE-FETCH; [[ "$*" == *PREVIOUS* ]] && tok=FAKE-OLD-FETCH
    printf '{"registry":"ocir.mock","username":"mockns/registry-fetch","token":"%s","repository_prefix":"mockns/fabrica/"}' "$tok" | base64 | tr -d '\n' ;;
  *"repository list"*) echo 0 ;;
  *"configuration get"*) echo false ;;
  *"--name registry-cleanup"*) echo '{"can-use-api-keys":true,"can-use-auth-tokens":false,"can-use-db-credentials":true}' ;;
  *"iam user list"*) echo '{"can-use-api-keys":false,"can-use-auth-tokens":true,"can-use-o-auth2-client-credentials":true}' ;;
  *) echo "unexpected: $*" >&2; exit 3 ;;
esac
STUB

# A registry that behaves as spec 015 wants: publish may push and tag under fabrica/, nobody deletes,
# fetch may only read, old tokens and anonymous calls are refused. STUB_MODE=deletes lets the
# publisher delete (research V3 failing).
cat > "$work/stubs/crane" <<'STUB'
#!/usr/bin/env bash
echo "crane $*" >> "$STUB_LOG"
if [[ "$1 $2" == "auth login" ]]; then
  mkdir -p "$DOCKER_CONFIG"; cat > "$DOCKER_CONFIG/token"; exit 0
fi
who="$(cat "$DOCKER_CONFIG/token" 2> /dev/null || true)"
cmd="$1"; target="${*: -1}"
[[ "$cmd" == append ]] && target="$(sed -n 's/.* -t \([^ ]*\).*/\1/p' <<<"$*")"
case "$who" in
  FAKE-PUBLISH)
    case "$cmd" in
      append) [[ "$target" == ocir.mock/mockns/fabrica/pons-test* ]] && exit 0; exit 1 ;;
      tag) # crane tag <image> <label>: the label now points at the image's digest.
        case "$2" in *proof-1) d=sha256:aaa ;; *proof-2) d=sha256:bbb ;; *) d=sha256:xxx ;; esac
        echo "$3 $d" >> "$STUB_STATE"; exit 0 ;;
      delete) [[ "$STUB_MODE" == deletes ]] && exit 0; exit 1 ;;
      digest)
        label="${target##*:}"
        moved="$(grep "^$label " "$STUB_STATE" 2> /dev/null | tail -1 | cut -d' ' -f2)"
        [[ -n "$moved" ]] && { echo "$moved"; exit 0; }
        case "$target" in *proof-1) echo sha256:aaa ;; *proof-2) echo sha256:bbb ;; *) echo sha256:xxx ;; esac ;;
      ls) echo proof-1 ;;
    esac ;;
  FAKE-FETCH) [[ "$cmd" == ls || "$cmd" == digest ]] && exit 0; exit 1 ;;
  *) exit 1 ;;
esac
STUB

cat > "$work/stubs/ssh" <<'STUB'
#!/usr/bin/env bash
echo "ssh $*" >> "$STUB_LOG"
input="$(cat)"
grep -q FAKE-FETCH <<<"$input" || { echo "7 fetch by fingerprint on prod-app|digests match|no token on stdin"; exit 0; }
echo "7 fetch by fingerprint on prod-app|digests match|digests match"
echo "7 registry addresses (V8: compare with the service gateway range)|recorded|192.0.2.1"
STUB
chmod +x "$work/stubs"/*

failed=0
fail() {
  echo "FAIL: $1" >&2
  failed=$((failed + 1))
}

run_proof() { # mode, want-exit, [stage]
  local code=0
  : > "$work/log"
  : > "$work/state"
  PATH="$work/stubs:$PATH" TMPDIR="$work/tmp" STUB_LOG="$work/log" STUB_STATE="$work/state" STUB_MODE="$1" SECRET_STAGE="${3:-CURRENT}" \
    PONS_PROFILE=pons PROOF_PROD_VAULT=ocid1.vault.oc1..mock PROOF_TENANCY=ocid1.tenancy.oc1..mock \
    bash "$proof" > "$work/out" 2>&1 || code=$?
  [[ "$code" == "$2" ]] || { fail "$1 ${3:-}: exit $code, want $2"; cat "$work/out" >&2; }
  ! grep -q 'FAKE-' "$work/log" || fail "$1 ${3:-}: a token reached a command-line argument"
  ! grep -q 'FAKE-' "$work/out" || fail "$1 ${3:-}: a token reached the output"
  [[ -z "$(ls -A "$work/tmp")" ]] || { fail "$1 ${3:-}: temporary files were left behind"; rm -rf "$work/tmp"/*; }
}

run_proof good 0
grep -q '^| 5 publisher deletes proof-x (V3) | refused | refused | yes |$' "$work/out" || fail "good: case 5 row"
grep -q '^| 3 overwrite release label proof-x | refused | ok | recorded |$' "$work/out" || fail "good: case 3 is recorded, not failed"
grep -q '^| 11 registry-cleanup credential types | can-use-api-keys | can-use-api-keys | yes |$' "$work/out" || fail "good: case 11 row"
[[ "$(grep -c '| \*\*NO\*\* |$' "$work/out" || true)" == 0 ]] || fail "good: a row failed"

run_proof deletes 1
grep -q '^| 5 publisher deletes proof-x (V3) | refused | ok | \*\*NO\*\* |$' "$work/out" || fail "deletes: case 5 must fail"

run_proof good 0 PREVIOUS
[[ "$(grep -c '| yes |$' "$work/out")" == 2 ]] || fail "previous: both old tokens refused"

echo "registry-proof: $((failed == 0 ? 1 : 0)) of 1 suites passed"
[[ "$failed" == 0 ]]
