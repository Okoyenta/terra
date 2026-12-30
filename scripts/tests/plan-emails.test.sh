#!/usr/bin/env bash
# Checks that scripts/plan-comment.sh hides email addresses. The repository is public, and Cloudflare's
# provider prints the address of whoever created a token (creator_email_at_creation) whenever a plan
# changes one: found on #122. Every address below is made up. No cloud, no Terraform.
#   usage: bash scripts/tests/plan-emails.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
filter="$root/scripts/plan-comment.sh"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

plan="$(cat <<'PLAN'
  # module.cloudflare_token["everyday"].cloudflare_account_token.this will be updated in-place
  ~ resource "cloudflare_account_token" "this" {
      ~ creator_email_at_creation = "leak.one+x@example.com" -> (known after apply)
      ~ endpoint                  = "leak_two@mail.example.co.uk" -> "LEAK-3@EXAMPLE.ORG"
        include                   = [{ email = { email = "leak4@example.com" } }, "leak5@example.com"]
        statement                 = "where address = 'leak6@example.com'"
        image                     = "ocir.example.com/fabrica/sites@sha256:0123abcd"
        name                      = "@.example.com"
    }

Plan: 0 to add, 1 to change, 0 to destroy.
PLAN
)"

for mode in --redact-only bootstrap; do
  out="$(bash "$filter" "$mode" <<<"$plan")"
  if grep -i leak <<<"$out" >&2; then fail "$mode: an email address is still shown"; fi
  grep -qF 'creator_email_at_creation = "(email hidden)" -> (known after apply)' <<<"$out" || fail "$mode: the line must stay, without the address"
  grep -qF 'fabrica/sites@sha256:0123abcd' <<<"$out" || fail "$mode: an image fingerprint was changed"
  grep -qF 'name                      = "@.example.com"' <<<"$out" || fail "$mode: a value that is not an address was changed"
  grep -qF '0 to add, 1 to change, 0 to destroy' <<<"$out" || fail "$mode: the counts were changed"
done

echo "plan-emails: passed"
