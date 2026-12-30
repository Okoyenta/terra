#!/usr/bin/env bash
# Build the pull-request comment for one root from `terraform show -no-color <planfile>` text on
# stdin (contracts/ci-workflows.md, plan.yml output). Writes markdown to stdout and the counts line
# to $GITHUB_OUTPUT (as `counts`) when that variable is set.
#   usage: terraform show -no-color tfplan | scripts/plan-comment.sh <root>
#          some-text | scripts/plan-comment.sh --redact-only   # redaction alone (plan.yml and apply.yml logs, drift.yml errors)
set -euo pipefail

# Defence in depth: Terraform already hides sensitive values; also redact anything that looks like
# a credential attribute, so no secret reaches a comment even if a provider forgets to mark it.
# A value runs to its closing quote, past escaped ones (\"), and a changed value is hidden on both
# sides of the arrow (spec 012 research R6; scripts/tests/alert-mail.test.sh).
# Email addresses are hidden too: the repository, its comments and its logs are public
# (scripts/tests/plan-emails.test.sh).
redact() {
  sed -E \
    -e 's/((key|secret|token|password|passphrase|content|private_key|value)[a-z_]*"?[[:space:]]*=[[:space:]]*)"([^"\\]|\\.)*"( -> "([^"\\]|\\.)*")?/\1"(redacted)"/I' \
    -e 's/(Bearer )[A-Za-z0-9._~+\/=-]+/\1(redacted)/g' \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/(email hidden)/g'
}

if [[ "${1:-}" == "--redact-only" ]]; then
  redact
  exit 0
fi

root="${1:?root required}"
max_chars="${PLAN_COMMENT_MAX_CHARS:-60000}"

plan="$(cat)"
redacted="$(redact <<<"$plan")"

# Counts always carry the import number (spec 002 research.md R8), so an adoption's imports are
# shown in bold and checked by apply.yml like any other change.
if grep -q "No changes." <<<"$redacted"; then
  counts="0 to import, 0 to add, 0 to change, 0 to destroy"
else
  counts="$(grep -oE '([0-9]+ to import, )?[0-9]+ to add, [0-9]+ to change, [0-9]+ to destroy' <<<"$redacted" | tail -1 || true)"
  if [[ -n "$counts" && "$counts" != *"to import"* ]]; then
    counts="0 to import, ${counts}"
  fi
  counts="${counts:-unknown}"
fi

risky="$(grep -E '^[[:space:]]*# .* (must be replaced|will be destroyed)' <<<"$redacted" | sed -E 's/^[[:space:]]*# /- /' || true)"

[[ -n "${GITHUB_OUTPUT:-}" ]] && echo "counts=${counts}" >> "$GITHUB_OUTPUT"

body="$redacted"
note=""
if (( ${#body} > max_chars )); then
  body="${body:0:max_chars}"
  note=$'\n_Plan truncated; the full text is attached to the workflow run as an artifact (7 days)._'
fi

cat <<MD
### plan: ${root}

**${counts}**

MD

if [[ -n "$risky" ]]; then
  printf '**Destroyed or replaced:**\n\n%s\n\n' "$risky"
fi

cat <<MD
<details><summary>Full plan</summary>

\`\`\`
${body}
\`\`\`
${note}
</details>
MD
