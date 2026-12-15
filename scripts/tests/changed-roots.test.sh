#!/usr/bin/env bash
# changed-roots.sh plans every root that reads the shared products list when it changes (spec 016
# research R2), and plan.yml's global guard covers the Pages projects and their domains (research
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
mkdir -p scripts stacks/global stacks/prod stacks/dev
cp "$script" scripts/changed-roots.sh
# Two roots read the list, one does not; a comment naming the file must not count.
echo 'locals { p = yamldecode(file("${path.module}/../products.yaml")) }' > stacks/global/products.tf
echo 'locals { p = yamldecode(file("${path.module}/../products.yaml")) }' > stacks/prod/products.tf
echo '# not products.yaml' > stacks/dev/main.tf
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
