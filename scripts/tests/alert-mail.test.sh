#!/usr/bin/env bash
# Guards for spec 012 (alert mail). Oracle's provider does not mark an SMTP credential's password as
# sensitive, so a plan that removes one prints it (research R6). This checks that the plan logs of
# plan.yml and apply.yml go through the redaction filter, and that the filter leaves no part of a
# password. No cloud, no Terraform. Every password below is made up.
#   usage: bash scripts/tests/alert-mail.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
filter="$root/scripts/plan-comment.sh"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# --- The filter hides the whole value -------------------------------------------------------------
# LEAK marks every piece of a password that must not survive.
cat > "$work/plan.txt" <<'PLAN'
  # module.identity["alert-mail"].oci_identity_smtp_credential.this["1"] will be destroyed
  - resource "oci_identity_smtp_credential" "this" {
      - description = "alert-mail 1" -> null
      - password    = "LEAKplain$;k<9" -> null
      - password    = "LEAKa\"LEAKb" -> null
      - password    = "LEAKa\\" -> null
      - password    = "LEAKa\\\"LEAKb\\" -> null
      ~ password    = "LEAKold" -> "LEAKnew"
      ~ password    = "LEAKo\"LEAKp" -> "LEAKn\"LEAKq" # forces replacement
      ~ password    = "LEAKold" -> (known after apply)
      ~ "password"  = "LEAKa\"LEAKb" -> "LEAKnew"
      ~ key         = "LEAKa\"LEAKb" -> null
    }

Plan: 1 to add, 2 to change, 3 to destroy.
PLAN
out="$(bash "$filter" --redact-only < "$work/plan.txt")"
if grep -q LEAK <<<"$out"; then
  grep LEAK <<<"$out" >&2
  fail "the filter left part of a password"
fi
grep -qF 'description = "alert-mail 1" -> null' <<<"$out" || fail "the filter changed a harmless attribute"
grep -qF '# forces replacement' <<<"$out" || fail "the filter removed the replacement note"
grep -qxF 'Plan: 1 to add, 2 to change, 3 to destroy.' <<<"$out" || fail "the filter changed the counts line"

comment="$(bash "$filter" bootstrap < "$work/plan.txt")"
! grep -q LEAK <<<"$comment" || fail "the pull-request comment shows part of a password"
grep -qF '0 to import, 1 to add, 2 to change, 3 to destroy' <<<"$comment" || fail "the comment lost its counts"

# --- The workflows use it -------------------------------------------------------------------------
# Prints the `run` text of each step that plans, with continued lines joined.
unfiltered_plans() {
  "$(command -v python || command -v python3)" - "$1" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
steps = re.split(r"(?m)^      - ", text)
plans = 0
for step in steps:
    step = re.sub(r"\\\n\s*", " ", step)
    for line in step.splitlines():
        if line.lstrip().startswith("#") or not re.search(r"\bterraform\b.*\splan\s", line):
            continue
        plans += 1
        if not re.search(r"2>&1 \| scripts/plan-comment\.sh --redact-only\s*$", line):
            print("not filtered: " + line.strip())
        if not re.search(r"(?m)^\s*set -(o|[a-z]*o) pipefail\s*$", step):
            print("no pipefail: " + line.strip())
if plans == 0:
    print("no plan step found")
PY
}

for wf in plan apply; do
  bad="$(unfiltered_plans "$root/.github/workflows/$wf.yml")"
  [[ -z "$bad" ]] || fail "$wf.yml: $bad"
done

# Self-check: the guard must catch a raw plan and a filter without pipefail.
printf '      - name: plan\n        run: terraform plan -out=tfplan\n' > "$work/raw.yml"
printf '      - name: plan\n        run: |\n          terraform plan -out=x 2>&1 | scripts/plan-comment.sh --redact-only\n' > "$work/nopipefail.yml"
[[ "$(unfiltered_plans "$work/raw.yml")" == *"not filtered"* ]] || fail "the guard missed a raw plan"
[[ "$(unfiltered_plans "$work/nopipefail.yml")" == "no pipefail"* ]] || fail "the guard missed a missing pipefail"

echo "alert-mail: ok (plan logs are filtered and the filter leaves no part of a password)"
