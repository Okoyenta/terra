#!/usr/bin/env bash
# Static guard for spec 011 FR-005, FR-006 and FR-011: which login keys a new server is given. The
# stack tests pass a mock key list, so only this reads the real files. It compares key material, not
# file names or comments. No cloud, no Terraform.
#   prod      = owner + pons-ci
#   uat, dev  = owner + pons-ci-uat-dev
#   usage: bash scripts/tests/login-keys.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# Prints every problem found in the repository at $1; prints nothing when all is well.
problems() {
  local r="$1" env f want name k
  declare -A key
  key[owner]="$(awk '{print $2}' "$r/stacks/prod/keys/owner.pub" 2>/dev/null)"
  key[pons-ci]="$(awk '{print $2}' "$r/stacks/prod/keys/pons-ci.pub" 2>/dev/null)"
  key[pons-ci-uat-dev]="$(awk '{print $2}' "$r/stacks/uat/keys/pons-ci-uat-dev.pub" 2>/dev/null)"
  for name in owner pons-ci pons-ci-uat-dev; do
    [[ -n "${key[$name]}" ]] || echo "no public key for $name"
  done
  [[ "${key[pons-ci]}" != "${key[pons-ci-uat-dev]}" ]] || echo "pons-ci and pons-ci-uat-dev are the same key"

  for env in prod uat dev; do
    want="pons-ci-uat-dev"; [[ "$env" == prod ]] && want="pons-ci"
    for f in "$r/stacks/$env/keys"/*; do
      if [[ "$f" != *.pub ]] || [[ "$(grep -c . "$f")" != 1 ]] || ! grep -qE '^ssh-(ed25519|rsa) [A-Za-z0-9+/=]+( .*)?$' <(tr -d '\r' <"$f"); then
        echo "stacks/$env/keys/$(basename "$f") is not one public key"
      fi
    done
    k="$(cat "$r/stacks/$env/keys"/*.pub | awk 'NF {print $2}' | sort)"
    [[ "$k" == "$(printf '%s\n' "${key[owner]}" "${key[$want]}" | sort)" ]] ||
      echo "stacks/$env/keys must hold exactly the owner's key and $want"
  done

  # A workflow that sets the variable would bypass the files.
  if grep -rliE 'ssh_public_keys' "$r/.github/workflows" 2>/dev/null; then echo "a workflow sets ssh_public_keys"; fi
}

found="$(problems "$root")"
if [[ -n "$found" ]]; then
  echo "FAIL: login keys (spec 011):" >&2
  echo "$found" >&2
  exit 1
fi

# Self-check: each mistake the guard exists for must be caught.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail=0
caught() { # description; the mistake is already made in $work/repo
  [[ -n "$(problems "$work/repo")" ]] || { echo "FAIL: the guard missed: $1" >&2; fail=1; }
}
fresh() {
  rm -rf "$work/repo"
  mkdir -p "$work/repo/.github/workflows"
  for env in prod uat dev; do
    mkdir -p "$work/repo/stacks/$env"
    cp -r "$root/stacks/$env/keys" "$work/repo/stacks/$env/keys"
  done
}
fresh; [[ -z "$(problems "$work/repo")" ]] || { echo "FAIL: the guard flagged a correct copy" >&2; fail=1; }
fresh; cp "$root/stacks/prod/keys/pons-ci.pub" "$work/repo/stacks/uat/keys/"; caught "uat accepts pons-ci"
fresh; cp "$root/stacks/prod/keys/pons-ci.pub" "$work/repo/stacks/dev/keys/renamed.pub"; caught "dev accepts pons-ci under another name"
fresh; cp "$root/stacks/uat/keys/pons-ci-uat-dev.pub" "$work/repo/stacks/prod/keys/"; caught "prod accepts pons-ci-uat-dev"
fresh; for e in uat dev; do cp "$root/stacks/prod/keys/pons-ci.pub" "$work/repo/stacks/$e/keys/pons-ci-uat-dev.pub"; done; caught "both pons keys are the same"
fresh; rm "$work/repo/stacks/dev/keys/owner.pub"; caught "dev lacks the owner's key"
fresh; echo "not a key" >"$work/repo/stacks/uat/keys/pons-ci-uat-dev"; caught "a file that is not a public key"
fresh; echo "TF_VAR_ssh_public_keys: x" >"$work/repo/.github/workflows/x.yml"; caught "a workflow sets the keys"

[[ "$fail" == 0 ]] && echo "login-keys: ok"
exit "$fail"
