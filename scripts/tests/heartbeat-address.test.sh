#!/usr/bin/env bash
# Static guard for spec 009 FR-009: the Better Stack heartbeat address is a credential and is never an
# output. terraform test can only check the outputs it names, so this catches a new output that
# carries the address (or the whole heartbeat, which contains it) from the heartbeat module or the
# prod stack. No cloud, no Terraform.
#   usage: bash scripts/tests/heartbeat-address.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# The address itself, or the whole heartbeat object.
pattern='\.url\b|betteruptime_heartbeat\.this[[:space:]]*$'

# Prints every output block (from `output "` to its closing brace) in the given files.
output_blocks() {
  awk '/^output "/{inside=1} inside{print FILENAME": "$0} inside && /^}/{inside=0}' "$@"
}

leaks() {
  output_blocks "$@" | grep -E "$pattern" || true
}

hits="$(leaks "$root"/modules/heartbeat/*.tf "$root"/stacks/prod/*.tf)"
if [[ -n "$hits" ]]; then
  echo "FAIL: an output carries the heartbeat address (spec 009 FR-009):" >&2
  echo "$hits" >&2
  exit 1
fi

# Self-check: the guard must catch both mistakes it exists for, and pass the outputs that are fine.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
printf 'output "url" {\n  value = betteruptime_heartbeat.this.url\n}\n' > "$work/url.tf"
printf 'output "hb" {\n  value = betteruptime_heartbeat.this\n}\n' > "$work/whole.tf"
printf 'output "id" {\n  value = betteruptime_heartbeat.this.id\n}\n' > "$work/id.tf"
[[ -n "$(leaks "$work/url.tf")" ]] || { echo "FAIL: the guard missed a url output" >&2; exit 1; }
[[ -n "$(leaks "$work/whole.tf")" ]] || { echo "FAIL: the guard missed a whole-heartbeat output" >&2; exit 1; }
[[ -z "$(leaks "$work/id.tf")" ]] || { echo "FAIL: the guard flagged the id output" >&2; exit 1; }

echo "heartbeat-address: ok (no output carries the heartbeat address)"
