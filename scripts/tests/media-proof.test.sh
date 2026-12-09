#!/usr/bin/env bash
# Table test of scripts/media-proof.sh (spec 007 T021). No cloud: `oci` and `aws` are stubs on PATH.
# Checks that a refusal counts as denied, that any other error or a wrongly allowed cross-store call
# fails the proof, and that no key value ever reaches the output.
#   usage: bash scripts/tests/media-proof.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../media-proof.sh"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT

cat >"$stubs/oci" <<'EOF'
#!/usr/bin/env bash
secret() { # bucket, id
  printf '{"access_key_id":"%s","secret_access_key":"FAKE-SECRET-VALUE-%s","endpoint":"https://mockns.compat.objectstorage.eu-frankfurt-1.oraclecloud.com","bucket":"%s"}' "$2" "$2" "$1" | base64 | tr -d '\n'
}
abort='{"target":"multipart-uploads","action":"ABORT","time-amount":7,"time-unit":"DAYS","is-enabled":true}'
case "$*" in
  *get-secret-bundle-by-name*pons-media-prod-s3*) secret ai-media-prod FAKE-PROD-ID ;;
  *get-secret-bundle-by-name*pons-media-staging-s3*) secret ai-media-staging FAKE-STAGING-ID ;;
  *"os bucket get"*ai-media-prod*) echo '{"data":{"public-access-type":"NoPublicAccess","versioning":"Enabled"}}' ;;
  *"os bucket get"*ai-media-staging*) echo '{"data":{"public-access-type":"NoPublicAccess","versioning":"Disabled"}}' ;;
  *object-lifecycle-policy*ai-media-prod*) echo "{\"data\":{\"items\":[{\"target\":\"previous-object-versions\",\"action\":\"DELETE\",\"time-amount\":30,\"time-unit\":\"DAYS\",\"is-enabled\":true},$abort]}}" ;;
  *object-lifecycle-policy*ai-media-staging*) echo "{\"data\":{\"items\":[$abort]}}" ;;
  *) echo "unexpected oci call: $*" >&2; exit 1 ;;
esac
EOF

# STUB_MODE: good (OCI behaves as designed), leak (cross-store calls succeed), weird (cross-store
# calls fail with a non-authorisation error).
cat >"$stubs/aws" <<'EOF'
#!/usr/bin/env bash
own="ai-media-staging"
[[ "${AWS_ACCESS_KEY_ID:-}" == FAKE-PROD-ID ]] && own="ai-media-prod"
op="" bucket="" vid="" body="" src="" last=""
while (($#)); do
  case "$1" in
    s3api) op="$2"; shift 2 ;;
    --bucket) bucket="$2"; shift 2 ;;
    --version-id) vid="$2"; shift 2 ;;
    --body) body="$2"; shift 2 ;;
    --copy-source) src="$2"; shift 2 ;;
    *) last="$1"; shift ;;
  esac
done
deny() { echo "An error occurred (AccessDenied) when calling the $op operation: Access Denied" >&2; exit 254; }
if [[ "$bucket" != "$own" ]]; then
  case "${STUB_MODE:-good}" in
    leak) ;;
    weird) echo "Could not connect to the endpoint URL" >&2; exit 255 ;;
    *) deny ;;
  esac
fi
case "$op" in
  put-bucket-acl) echo "An error occurred (NotImplemented) when calling the PutBucketAcl operation" >&2; exit 254 ;;
  put-bucket-versioning) deny ;;
  delete-object) [[ -n "$vid" ]] && deny; exit 0 ;;
  put-object)
    n=$(( $(cat "$STUB_DIR/n" 2>/dev/null || echo 0) + 1 )); echo "$n" >"$STUB_DIR/n"
    cp "$body" "$STUB_DIR/v-$n"; cp "$body" "$STUB_DIR/current"; echo "v-$n" ;;
  copy-object) cp "$STUB_DIR/${src##*versionId=}" "$STUB_DIR/current" ;;
  get-object) cp "$STUB_DIR/current" "$last" 2>/dev/null || : >"$last" ;;
  list-object-versions) echo '{"Versions":[{"VersionId":"v-1"},{"VersionId":"v-2"}]}' ;;
  list-objects-v2) echo '{}' ;;
  *) echo "unexpected aws op: $op" >&2; exit 1 ;;
esac
EOF
chmod +x "$stubs/oci" "$stubs/aws"

fails=0
check() { # mode, expected exit (0 or nonzero)
  local mode="$1" want="$2" out code=0
  rm -f "$stubs"/n "$stubs"/v-* "$stubs"/current
  out="$(PATH="$stubs:$PATH" STUB_MODE="$mode" STUB_DIR="$stubs" PONS_PROFILE=pons OCI_CLI_PROFILE=owner \
    PROOF_PROD_VAULT=ocid1.vault.oc1..mock PROOF_REGION=eu-frankfurt-1 PROOF_NAMESPACE=mockns \
    bash "$script" 2>&1)" || code=$?
  if [[ "$want" == 0 && "$code" -ne 0 ]] || [[ "$want" != 0 && "$code" -eq 0 ]]; then
    echo "FAIL $mode: exit $code, wanted $want"; echo "$out" | grep -F '**NO**' || echo "$out" | tail -5
    fails=$((fails + 1))
  elif grep -q 'FAKE-SECRET-VALUE' <<<"$out"; then
    echo "FAIL $mode: a key value reached the output"; fails=$((fails + 1))
  else
    echo "ok   $mode (exit $code)"
  fi
}

check good 0
check leak nonzero
check weird nonzero

[[ "$fails" -eq 0 ]] || { echo "$fails media-proof case(s) failed"; exit 1; }
echo "media-proof: all cases passed"
