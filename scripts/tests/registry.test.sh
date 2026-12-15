#!/usr/bin/env bash
# Guards for spec 015 (app image registry; FR-017, FR-023, research R6, V5). Checks that no Terraform
# output carries a registry auth token, that the plan-log filter leaves no part of one, that pons's
# fetching secret is on both of pons's lists, and that the plan and apply workflows pass the token labels.
# No cloud, no Terraform. Every token below is made up.
#   usage: bash scripts/tests/registry.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
py="$(command -v python || command -v python3)"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# --- The plan-log filter hides the whole token ----------------------------------------------------
cat > "$work/plan.txt" <<'PLAN'
  # module.identity["registry-fetch"].oci_identity_auth_token.this["1"] will be destroyed
  - resource "oci_identity_auth_token" "this" {
      - description = "registry-fetch 1" -> null
      - token       = "LEAKa;B9:x(" -> null
      ~ token       = "LEAKold" -> "LEAKnew"
      ~ token       = "LEAKa\"LEAKb" -> (known after apply)
    }

Plan: 0 to add, 0 to change, 1 to destroy.
PLAN
out="$(bash "$root/scripts/plan-comment.sh" --redact-only < "$work/plan.txt")"
if grep -q LEAK <<<"$out"; then
  grep LEAK <<<"$out" >&2
  fail "the filter left part of a token"
fi
grep -qF 'description = "registry-fetch 1" -> null' <<<"$out" || fail "the filter changed a harmless attribute"

# --- No output carries a token --------------------------------------------------------------------
# An output may list a token's description and dates (the key inventory), nothing else of it.
leaky_outputs() {
  "$py" - "$@" <<'PY'
import pathlib, re, sys
for base in sys.argv[1:]:
    for path in sorted(pathlib.Path(base).rglob("*.tf")):
        if ".terraform" in path.parts:
            continue
        text = path.read_text(encoding="utf-8")
        for m in re.finditer(r'(?ms)^output "([^"]+)" \{$.*?^\}$', text):
            block, where = m.group(0), f"{path.as_posix()}: output {m.group(1)}"
            if re.search(r"oci_identity_auth_token\.this\[[^]]*\]\.token\b", block) or "auth_token_delivered" in block:
                print(where)
                continue
            loops = re.findall(r"for \w+, (\w+) in oci_identity_auth_token\.this\b", block)
            if len(loops) != block.count("oci_identity_auth_token"):
                print(where)
            for var in loops:
                if re.search(rf"(?<![-\w]){var}(?![-\w])(?! in oci_identity_auth_token\.this)(?!\.(description|time_created)\b)", block):
                    print(where)
PY
}

bad="$(leaky_outputs "$root/bootstrap" "$root/modules" "$root/stacks")"
[[ -z "$bad" ]] || fail "an output carries a registry token: $bad"

# Self-check: the token, the whole resource and a whole loop item must all be caught.
mkdir "$work/leaks"
cat > "$work/leaks/outputs.tf" <<'TF'
output "one" {
  value = oci_identity_auth_token.this["1"].token
}
output "two" {
  value = oci_identity_auth_token.this
}
output "three" {
  value = [for k, t in oci_identity_auth_token.this : t]
}
output "fine" {
  value = [for k, t in oci_identity_auth_token.this : t.description]
}
TF
found="$(leaky_outputs "$work/leaks" | tr -d '\r' | sed 's/.*output //' | tr '\n' ' ')"
[[ "$found" == "one two three " ]] || fail "the output guard found: $found"

# --- pons's fetching secret is on both lists ------------------------------------------------------
tr -d '\r' < "$root/bootstrap/variables.tf" | sed -n '/^variable "pons_secret_names"/,/^}/p' | grep -qF '"pons-registry-fetch",' ||
  fail "pons-registry-fetch is not in pons_secret_names (bootstrap/variables.tf)"
tr -d '\r' < "$root/scripts/scope-proof.sh" | sed -n '/^pons_prod_secrets=(/,/^)/p' | grep -qx '  pons-registry-fetch' ||
  fail "pons-registry-fetch is not in pons_prod_secrets (scripts/scope-proof.sh)"

# --- The workflows pass the token labels ----------------------------------------------------------
for wf in plan apply; do
  for v in PUBLISH FETCH; do
    lower="$(tr 'A-Z' 'a-z' <<<"$v")"
    grep -qF "TF_VAR_registry_${lower}_tokens: \${{ vars.REGISTRY_${v}_TOKENS || '[\"1\"]' }}" "$root/.github/workflows/$wf.yml" ||
      fail "$wf.yml does not pass REGISTRY_${v}_TOKENS"
  done
done

echo "registry: all checks passed"
