#!/usr/bin/env bash
# changed-roots.sh plans every root that reads a shared list (stacks/products.yaml, spec 016 research
# R2; stacks/domains.yaml, spec 017 research R1) when that list changes, and plan.yml's global guard covers the Pages projects and their domains (research
# R6). The script runs on a throwaway git repository with stub roots.
#   usage: bash scripts/tests/changed-roots.test.sh
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$repo_root/scripts/changed-roots.sh"
fail=0

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$work"
git init -q
git config user.email test@example.invalid
git config user.name test
git config core.autocrlf false
mkdir -p scripts bootstrap stacks/global stacks/prod stacks/dev
cp "$script" scripts/changed-roots.sh
# Two roots read the list, one does not; a comment naming the file must not count.
echo 'locals { p = yamldecode(file("${path.module}/../products.yaml")) }' > stacks/global/products.tf
echo 'locals { p = yamldecode(file("${path.module}/../products.yaml")) }' > stacks/prod/products.tf
printf '# not products.yaml\n# not domains.yaml\n' > stacks/dev/main.tf
# bootstrap and prod read the domains list; global reads only the products list here, so each list must
# select its own readers.
echo 'variable "domains_file" { default = "../stacks/domains.yaml" }' > bootstrap/variables.tf
echo 'variable "domains_file" { default = "../domains.yaml" }' > stacks/prod/variables.tf
echo 'a.example: {}' > stacks/domains.yaml
echo 'lumen: {}' > stacks/products.yaml
git add -A && git commit -qm base

expect() {
  local name="$1" want="$2" got
  got="$(bash scripts/changed-roots.sh HEAD~1 HEAD)"
  if [[ "$got" != "$want" ]]; then
    echo "FAIL $name: want $want, got $got" >&2
    fail=1
  fi
}

printf 'lumen: {}\ndemo: {}\n' > stacks/products.yaml
git commit -qam "add a product"
expect "products list change" '["global", "prod"]'

printf 'a.example: {}\nb.example: {}\n' > stacks/domains.yaml
git commit -qam "add a domain"
expect "domains list change" '["bootstrap", "prod"]'

echo '# change' >> stacks/dev/main.tf
git commit -qam "dev only"
expect "dev change" '["dev"]'

# plan.yml's global guard pattern covers the backup stores, the Pages projects and their domains.
guard="$(grep -E "grep -E '[^']*cloudflare_r2_bucket" "$repo_root/.github/workflows/plan.yml" || true)"
for kind in cloudflare_r2_bucket cloudflare_pages_project cloudflare_pages_domain; do
  pattern="$(sed -E "s/.*grep -E '([^']*)'.*/\1/" <<<"$guard")"
  if [[ -z "$pattern" ]] || ! grep -qE "$pattern" <<<"# module.web_apps.${kind}.this[\"lumen\"] will be destroyed"; then
    echo "FAIL plan.yml's global allow-destroy guard does not match $kind" >&2
    fail=1
  fi
done

if (( fail == 0 )); then echo "changed-roots: passed"; fi
(( fail == 0 ))
