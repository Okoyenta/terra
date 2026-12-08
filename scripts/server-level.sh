#!/usr/bin/env bash
# Is a change server-level (network, firewall, image, boot step, server module, the uat stack)? Such
# a pull request needs a successful uat create on its head commit before merge (constitution VI;
# spec 005 FR-014, research R10). The prefixes live in scripts/server-level-paths.txt.
#
#   usage: scripts/server-level.sh match <path>...        print the paths that are server-level
#          scripts/server-level.sh diff <base> <head>     the same, for the files changed between refs
#
# `match` is pure, so scripts/tests/server-level.test.sh tests it without git.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
prefixes=()
while IFS= read -r line; do
  line="${line%$'\r'}" # tolerate a Windows checkout of the list
  [[ -z "$line" || "$line" == \#* ]] && continue
  prefixes+=("$line")
done <"$here/server-level-paths.txt"

match() {
  local path prefix
  for path in "$@"; do
    for prefix in "${prefixes[@]}"; do
      if [[ "$path" == "$prefix"* ]]; then
        echo "$path"
        break
      fi
    done
  done
}

cmd="${1:-}"
shift || true
case "$cmd" in
  match) match "$@" ;;
  diff)
    mapfile -t changed < <(git diff --name-only "${1:?base ref required}" "${2:?head ref required}")
    match "${changed[@]}"
    ;;
  *)
    echo "usage: $0 match <path>... | diff <base> <head>" >&2
    exit 2
    ;;
esac
