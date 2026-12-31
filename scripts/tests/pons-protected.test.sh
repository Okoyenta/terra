#!/usr/bin/env bash
# Test of scripts/pons-protected.py (pons contract registry-cleanup.md): the versions pons's version files
# name now and before each entry's last change, from main's first-parent history. No network: a scratch
# repository shaped like pons's. The same cases as pons's tests/test_versions.py "Protected".
#   usage: bash scripts/tests/pons-protected.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$root/scripts/pons-protected.py"
# A Python with PyYAML, as the workflow has once the OCI CLI is installed.
python=""
for candidate in python3 python; do
  if command -v "$candidate" > /dev/null && "$candidate" -c 'import yaml' 2> /dev/null; then
    python="$candidate"
    break
  fi
done
[[ -n "$python" ]] || { echo "FAIL: no Python with PyYAML (pip install pyyaml)" >&2; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

one="sha256:$(printf '1%.0s' {1..64})"
two="sha256:$(printf '2%.0s' {1..64})"
three="sha256:$(printf '3%.0s' {1..64})"

pass=0
failed=0
fail() {
  echo "FAIL: $1" >&2
  failed=$((failed + 1))
}

repo() { # a fresh scratch pons with empty version files on main
  rm -rf "$work/pons"
  mkdir -p "$work/pons/environments/staging" "$work/pons/environments/prod"
  git -C "$work/pons" init --quiet --initial-branch=main
  printf 'images: {}\n' > "$work/pons/environments/staging/versions.yml"
  printf 'images: {}\n' > "$work/pons/environments/prod/versions.yml"
  printf 'sites: {}\n' > "$work/pons/environments/prod/sites.yml"
  commit start
}
commit() {
  git -C "$work/pons" add -A
  git -C "$work/pons" -c user.name=t -c user.email=t@example.invalid commit --quiet --allow-empty -m "$1"
}
release() { # environment digest
  printf 'images:\n  pons-test:\n    version: "1"\n    digest: %s\n' "$2" > "$work/pons/environments/$1/versions.yml"
}
sites() { # name=image ...
  local pair
  { echo "sites:"; for pair in "$@"; do printf '  %s:\n    on: app\n    image: %s\n' "${pair%%=*}" "${pair#*=}"; done; } \
    > "$work/pons/environments/prod/sites.yml"
}
expect() { # name, want (lines joined by ;)
  local got code=0
  got="$("$python" "$script" "$work/pons" main 2>&1 | tr -d '\r' | paste -sd ';' -)" || code=$?
  if [[ "$got" == "$2" ]]; then pass=$((pass + 1)); else fail "$1: got '$got' (exit $code), want '$2'"; fi
}

repo
expect "nothing named" ""

repo
release staging "$one"; commit "staging 1"
release staging "$two"; commit "staging 2"
release staging "$three"; commit "staging 3"
release prod "$one"; commit "prod 1"
expect "current and before the last change" \
  "fabrica/pons-test $one prod current;fabrica/pons-test $three staging current;fabrica/pons-test $two staging previous"

repo
release staging "$one"; commit "staging 1"
release staging "$two"; commit "staging 2"
release staging "$one"; commit "Revert staging 2"
expect "a revert keeps the digest it reverted from" \
  "fabrica/pons-test $one staging current;fabrica/pons-test $two staging previous"

repo
release staging "$one"; commit "staging 1"
printf '# a comment\nimages:\n  pons-test:\n    version: "1"\n    digest: %s\n' "$one" > "$work/pons/environments/staging/versions.yml"
commit "a comment"
expect "a change elsewhere in the file is not a change of the entry" "fabrica/pons-test $one staging current"

repo
release staging "$one"; commit "staging 1"
release staging "$two"
expect "main is read, not the working copy" "fabrica/pons-test $one staging current"

repo
git -C "$work/pons" switch --quiet --create side
release staging "$one"; commit "staging 1 on a branch"
release staging "$two"; commit "staging 2 on a branch"
git -C "$work/pons" switch --quiet main
git -C "$work/pons" -c user.name=t -c user.email=t@example.invalid merge --quiet --no-ff --no-edit side
expect "a merged branch counts through main's own history" "fabrica/pons-test $two staging current"

# Hosted sites: the same cases as pons's tests/test_sites.py "Built".
repo
sites "blog=fabrica/sites@$one" "other=docker.io/a/b@$three"; commit "blog 1"
sites "blog=fabrica/sites@$two" "other=docker.io/a/b@$three"; commit "blog 2"
expect "a site's image now and before, and only images of ours" \
  "fabrica/sites $two prod current;fabrica/sites $one prod previous"
printf 'sites: {}\n' > "$work/pons/environments/prod/sites.yml"; commit "remove blog"
expect "a removed site keeps what it held last, for a revert" "fabrica/sites $two prod previous"
for bad in 'sites: [broken' 'sites:' 'sites: {blog: {image: "fabrica/sites:latest"}}'; do
  repo
  printf '%s\n' "$bad" > "$work/pons/environments/prod/sites.yml"; commit "broken sites"
  code=0; "$python" "$script" "$work/pons" main > /dev/null 2>&1 || code=$?
  if [[ "$code" == 1 ]]; then pass=$((pass + 1)); else fail "sites file '$bad': exit $code, want 1"; fi
done
repo
git -C "$work/pons" rm --quiet environments/prod/sites.yml; commit "no sites file"
code=0; "$python" "$script" "$work/pons" main > /dev/null 2>&1 || code=$?
if [[ "$code" == 1 ]]; then pass=$((pass + 1)); else fail "a missing sites file: exit $code, want 1"; fi

# Unreadable files: exit 1, so the workflow deletes nothing that run.
repo
printf 'images: [broken\n' > "$work/pons/environments/prod/versions.yml"; commit "broken"
code=0; "$python" "$script" "$work/pons" main > /dev/null 2>&1 || code=$?
if [[ "$code" == 1 ]]; then pass=$((pass + 1)); else fail "a broken file: exit $code, want 1"; fi
repo
git -C "$work/pons" rm --quiet environments/prod/versions.yml; commit "no prod file"
code=0; "$python" "$script" "$work/pons" main > /dev/null 2>&1 || code=$?
if [[ "$code" == 1 ]]; then pass=$((pass + 1)); else fail "a missing file: exit $code, want 1"; fi
code=0; "$python" "$script" "$work/pons" nothing-here > /dev/null 2>&1 || code=$?
if [[ "$code" == 1 ]]; then pass=$((pass + 1)); else fail "an unknown ref: exit $code, want 1"; fi

echo "pons-protected: $pass passed, $failed failed"
[[ "$failed" == 0 ]]
