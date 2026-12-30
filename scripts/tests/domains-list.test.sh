#!/usr/bin/env bash
# stacks/domains.yaml names each domain once (spec 017 FR-009; data-model.md Domain entry, key).
# Terraform's yamldecode is not relied on to refuse a repeated key, so this scans the top-level keys.
#   usage: bash scripts/tests/domains-list.test.sh
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# Prints each top-level key that appears more than once, quotes and CR removed.
repeated_keys() {
  tr -d "\r\"'" < "$1" | sed -nE 's/^([^[:space:]#][^:]*):([[:space:]].*)?$/\1/p' | sort | uniq -d
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail=0

printf 'a.example:\n  zone_id: x\n"a.example":\n  zone_id: y\n# b.example:\nb.example: {}\n' > "$work/repeated.yaml"
if [[ "$(repeated_keys "$work/repeated.yaml")" != "a.example" ]]; then
  echo "FAIL the check does not find a repeated domain" >&2
  fail=1
fi

repeated="$(repeated_keys "$repo_root/stacks/domains.yaml")"
if [[ -n "$repeated" ]]; then
  echo "FAIL stacks/domains.yaml lists a domain more than once: $repeated" >&2
  fail=1
fi

if (( fail == 0 )); then echo "domains-list: passed"; fi
(( fail == 0 ))
