#!/usr/bin/env bash
# Static guard for spec 009 FR-009 and spec 013 FR-009: a Better Stack heartbeat address is a
# credential and is never an output. terraform test can only check the outputs it names, so this
# catches a new output that carries an address (or a whole heartbeat or heartbeat module call, which
# would carry one if the module ever output it) from the heartbeat module or the prod stack.
# No cloud, no Terraform.
#   usage: bash scripts/tests/heartbeat-address.test.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# The address itself, the whole heartbeat object, or a whole heartbeat module call (spec 013 research R7).
pattern='\.url\b|betteruptime_heartbeat\.this[[:space:]]*$|module\.(backup|monitoring)_heartbeat(\[[^]]*\])?[[:space:]]*$|in[[:space:]]+module\.(backup|monitoring)_heartbeat[[:space:]]*:[[:space:]]*[a-z_]+[[:space:]]*=>[[:space:]]*[a-z_]+[[:space:]]*\}'

# Prints every output block (from `output "` to its closing brace) in the given files.
output_blocks() {
  awk '/^output "/{inside=1} inside{print FILENAME": "$0} inside && /^}/{inside=0}' "$@"
}

leaks() {
  output_blocks "$@" | grep -E "$pattern" || true
}

hits="$(leaks "$root"/modules/heartbeat/*.tf "$root"/stacks/prod/*.tf)"
if [[ -n "$hits" ]]; then
  echo "FAIL: an output carries a heartbeat address (spec 009 FR-009, spec 013 FR-009):" >&2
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
printf 'output "all" {\n  value = module.backup_heartbeat\n}\n' > "$work/module.tf"
printf 'output "one" {\n  value = module.backup_heartbeat["mysql_prod"]\n}\n' > "$work/module-one.tf"
printf 'output "each" {\n  value = { for k, m in module.backup_heartbeat : k => m }\n}\n' > "$work/module-each.tf"
printf 'output "ids" {\n  value = { for k, m in module.backup_heartbeat : k => m.secret_id }\n}\n' > "$work/ids.tf"
[[ -n "$(leaks "$work/module.tf")" ]] || { echo "FAIL: the guard missed a whole-module output" >&2; exit 1; }
[[ -n "$(leaks "$work/module-one.tf")" ]] || { echo "FAIL: the guard missed a whole-instance output" >&2; exit 1; }
[[ -n "$(leaks "$work/module-each.tf")" ]] || { echo "FAIL: the guard missed a map of whole instances" >&2; exit 1; }
[[ -z "$(leaks "$work/ids.tf")" ]] || { echo "FAIL: the guard flagged the secret-id map" >&2; exit 1; }

echo "heartbeat-address: ok (no output carries a heartbeat address)"
