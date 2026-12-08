#!/usr/bin/env bash
# The uat root holds only OCI and time (spec 005 FR-007, FR-011; research R1): no Cloudflare or
# random provider (a uat run has no Cloudflare credential, and creates no Cloudflare object) and no
# terraform_remote_state (uat reads no other stack's state). Checked on the files, since a mocked
# terraform test cannot see which providers a root declares.
#   usage: bash scripts/tests/uat-root.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../stacks/uat" && pwd)"
fail=0

# Comments may name what is absent; only code lines count.
hits="$(grep -nE 'cloudflare|terraform_remote_state|hashicorp/random|betteruptime' "$root"/*.tf | grep -vE '^[^:]+:[0-9]+:\s*#' || true)"
if [[ -n "$hits" ]]; then
  echo "FAIL stacks/uat must not use Cloudflare, random, Better Stack or another stack's state:" >&2
  echo "$hits" >&2
  fail=1
fi

lock_hits="$(grep -E '^provider ' "$root/.terraform.lock.hcl" | grep -vE '"registry.terraform.io/(oracle/oci|hashicorp/time)"' || true)"
if [[ -n "$lock_hits" ]]; then
  echo "FAIL stacks/uat/.terraform.lock.hcl locks providers other than oci and time:" >&2
  echo "$lock_hits" >&2
  fail=1
fi

# Every module uat calls is one prod also calls (constitution V: uat tests prod's code).
for m in $(grep -hoE 'source\s*=\s*"\.\./\.\./modules/[a-z0-9-]+"' "$root"/*.tf | sed -E 's#.*modules/([a-z0-9-]+)"#\1#' | sort -u); do
  if ! grep -qE "source\s*=\s*\"\.\./\.\./modules/${m}\"" "$root"/../prod/*.tf; then
    echo "FAIL stacks/uat calls modules/$m, which prod does not use" >&2
    fail=1
  fi
done

if (( fail == 0 )); then echo "uat-root: passed"; fi
(( fail == 0 ))
