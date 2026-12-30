#!/usr/bin/env bash
# Print, as a JSON array, the Terraform roots affected by the changes between two refs
# (contracts/ci-workflows.md, plan.yml root detection).
#   usage: scripts/changed-roots.sh <base-ref> <head-ref>
set -euo pipefail

base="${1:?base ref required}"
head="${2:?head ref required}"
root_dir="$(git rev-parse --show-toplevel)"
cd "$root_dir"

changed="$(git diff --name-only "$base" "$head")"

# Modules a root uses: every local "../modules/<name>" source in its .tf files.
modules_of() {
  grep -hoE 'source\s*=\s*"\.\./(\.\./)?modules/[a-z0-9-]+"' "$1"/*.tf 2>/dev/null \
    | sed -E 's#.*modules/([a-z0-9-]+)".*#\1#' | sort -u
}

roots=()
candidates=()
[[ -d bootstrap ]] && candidates+=("bootstrap")
for s in stacks/*/; do [[ -d "$s" ]] && candidates+=("${s%/}"); done

for root in "${candidates[@]}"; do
  hit=false
  if grep -qE "^${root}/" <<<"$changed"; then hit=true; fi
  if ! $hit; then
    while read -r m; do
      [[ -z "$m" ]] && continue
      if grep -qE "^modules/${m}/" <<<"$changed"; then hit=true; break; fi
    done < <(modules_of "$root")
  fi
  # A shared list (products, spec 016 research R2; domains, spec 017 research R1) affects every root
  # whose code reads that list.
  for list in products domains; do
    if ! $hit && grep -qE "^stacks/${list}\.yaml$" <<<"$changed" \
      && grep -hE "${list}\.yaml" "$root"/*.tf 2>/dev/null | grep -qvE '^\s*#'; then
      hit=true
    fi
  done
  # Toolchain changes affect every root.
  if ! $hit && grep -qE '^\.terraform-version$' <<<"$changed"; then hit=true; fi
  if $hit; then roots+=("$(basename "$root")"); fi
done

if [[ ${#roots[@]} -eq 0 ]]; then
  echo "[]"
else
  printf '%s\n' "${roots[@]}" | python3 -c 'import json,sys; print(json.dumps([l.strip() for l in sys.stdin if l.strip()]))'
fi
