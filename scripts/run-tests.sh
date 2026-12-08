#!/usr/bin/env bash
# Run every plan-and-mock test suite (FR-003). Refuses to run with cloud credentials present, so a
# test can never reach a real tenancy or account.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

leaked="$(env | cut -d= -f1 | grep -E '^(OCI_|CLOUDFLARE_|BETTERUPTIME_|TF_VAR_)' || true)"
if [[ -n "$leaked" ]]; then
  echo "Refusing to run tests: credential-like variables are set:" >&2
  echo "$leaked" >&2
  exit 2
fi

roots=()
[[ -d bootstrap/tests ]] && roots+=("bootstrap")
# Stacks (spec 002 onwards) carry their own invariant suites.
for dir in stacks/*/; do
  [[ -d "$dir" ]] || continue
  dir="${dir%/}"
  if compgen -G "$dir/tests/*.tftest.hcl" >/dev/null; then
    roots+=("$dir")
  fi
done
for dir in modules/*/; do
  dir="${dir%/}"
  if compgen -G "$dir/tests/*.tftest.hcl" >/dev/null; then
    roots+=("$dir")
  fi
done

if [[ ${#roots[@]} -eq 0 ]]; then
  echo "No test suites found." >&2
  exit 1
fi

for root in "${roots[@]}"; do
  echo "::group::terraform test ${root}"
  terraform -chdir="$root" init -backend=false -input=false -no-color >/dev/null
  # The test itself runs behind an unroutable proxy: any real API call fails the suite (SC-003).
  HTTPS_PROXY="http://127.0.0.1:9" HTTP_PROXY="http://127.0.0.1:9" NO_PROXY=""     terraform -chdir="$root" test -no-color
  echo "::endgroup::"
done

# Script table tests (spec 004 capacity retry, spec 005 uat age, server-level paths, uat root).
scripts_run=0
for t in scripts/tests/*.test.sh; do
  [[ -f "$t" ]] || continue
  echo "::group::${t}"
  bash "$t"
  echo "::endgroup::"
  scripts_run=$((scripts_run + 1))
done

echo "All ${#roots[@]} test suites and ${scripts_run} script tests passed."
