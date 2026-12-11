#!/usr/bin/env bash
# Static checks on the dev root that a mocked plan cannot make (spec 010 FR-001, FR-004, FR-008,
# FR-016, FR-019; research R1). Checked on the files:
#   - the instance never sets `state`, so running or stopped is never drift (research R1);
#   - the dev tunnel's down alert is off (FR-016);
#   - no peering, DRG, local peering gateway or internet gateway in dev (FR-001);
#   - global's is the only state dev reads (FR-004);
#   - every module dev calls is one prod also calls (constitution V).
#   usage: bash scripts/tests/dev-root.test.sh [root]   (root defaults to stacks/dev; tests pass a copy)
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
root="${1:-$repo/stacks/dev}"
fail=0
no() { echo "FAIL $*" >&2; fail=1; }

# Comments may name what is absent; only code lines count.
code() { grep -nE "$1" "${@:2}" | grep -vE '^[^:]+:[0-9]+:\s*#' || true; }

# The instance lives in modules/server (dev declares no resources, checked below). Look inside its
# oci_core_instance block only: data sources use `state = "ACTIVE"` as a filter.
instance_block="$(awk '/^resource "oci_core_instance"/{on=1} on{print} on&&/^}/{exit}' "$repo"/modules/server/main.tf)"
if [[ -z "$instance_block" ]]; then
  no "modules/server/main.tf has no oci_core_instance block to check"
elif grep -vE '^\s*#' <<<"$instance_block" | grep -qE '^\s*state\s*='; then
  no "the server module's instance sets state: the running state must never be configuration (spec 010 research R1)"
fi

if [[ -z "$(code '^\s*alert_on_down\s*=\s*false' "$root"/main.tf)" ]]; then
  no "stacks/dev must set alert_on_down = false on its tunnel (spec 010 FR-016)"
fi

hits="$(code 'oci_core_(drg|local_peering_gateway|remote_peering_connection|internet_gateway|cross_connect)' "$root"/*.tf)"
[[ -n "$hits" ]] && no "dev must have no peering or internet gateway (spec 010 FR-001): $hits"

states="$(code 'data\s+"terraform_remote_state"' "$root"/*.tf)"
if [[ "$(wc -l <<<"$states")" -ne 1 ]] || ! grep -q '"global"' <<<"$states"; then
  no "dev must read exactly one other stack's state, global's (spec 010 FR-004): $states"
fi
if [[ -z "$(code 'key\s*=\s*"stacks/global/terraform.tfstate"' "$root"/main.tf)" ]]; then
  no "dev's remote state must be global's key"
fi

for m in $(grep -hoE 'source\s*=\s*"\.\./\.\./modules/[a-z0-9-]+"' "$root"/*.tf | sed -E 's#.*modules/([a-z0-9-]+)"#\1#' | sort -u); do
  if ! grep -qE "source\s*=\s*\"\.\./\.\./modules/${m}\"" "$repo"/stacks/prod/*.tf; then
    no "stacks/dev calls modules/$m, which prod does not use"
  fi
done

if [[ -n "$(code '^\s*resource\s+"' "$root"/*.tf)" ]]; then
  no "stacks/dev must only wire modules: it declares resources (constitution V)"
fi

if (( fail == 0 )); then echo "dev-root: passed"; fi
(( fail == 0 ))
