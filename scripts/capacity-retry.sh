#!/usr/bin/env bash
# Applies a saved, count-checked prod or uat plan, and survives OCI running out of Arm capacity (spec 004
# research R7, US7). On "Out of host capacity" it waits, re-plans in the next availability domain
# and applies again, at most 3 attempts in all. A re-plan is applied only if it stays inside the
# counts the owner reviewed: 0 to import, no more adds or changes, and no destroy or replace other
# than an instance a failed launch left tainted. Anything else stops at once.
#
#   usage: scripts/capacity-retry.sh run <root dir> <reviewed counts>      (apply.yml for prod; uat.yml for uat, spec 005)
#          scripts/capacity-retry.sh decide <apply log> <attempts done> [<re-plan text> <reviewed>]
#
# `decide` prints retry, stop or apply on its first line, then the reason. It is pure, so
# scripts/tests/capacity-retry.test.sh can test every decision without a cloud.
# Never -target, never -lock=false, and every apply is of a saved plan file.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
max_attempts=3
counts_pattern='[0-9]+ to import, [0-9]+ to add, [0-9]+ to change, [0-9]+ to destroy'
tainted_instance='^[[:space:]]*# module\.server\["[a-z][a-z0-9-]*"\]\.oci_core_instance\.this is tainted, so must be replaced$'

# Counts of a plan's text, always with the import number (same rule as plan.yml's comment).
counts_of() {
  "$here/plan-comment.sh" capacity-retry <"$1" | grep -oE "$counts_pattern" | head -1 || true
}

# n-th number of a counts line: 1 import, 2 add, 3 change, 4 destroy.
nth() {
  grep -oE '[0-9]+' <<<"$1" | sed -n "${2}p"
}

decide() {
  local log="$1" attempts="$2" plan="${3-}" reviewed="${4-}"

  if ! grep -q 'Out of host capacity' "$log"; then
    printf 'stop\nThe apply failed for a reason other than capacity; nothing is retried.\n'
    return
  fi

  # Before a re-plan: retry while attempts remain.
  if [[ -z "$plan" ]]; then
    if ((attempts >= max_attempts)); then
      printf 'stop\nOut of host capacity after %d attempts; giving up (runbook capacity-retry).\n' "$attempts"
    else
      printf 'retry\nOut of host capacity on attempt %d; re-planning in the next availability domain.\n' "$attempts"
    fi
    return
  fi

  # After a re-plan: apply only inside the reviewed counts.
  local want now
  want="$(grep -oE "$counts_pattern" <<<"$reviewed" | head -1 || true)"
  now="$(counts_of "$plan")"
  if [[ -z "$want" ]]; then
    printf 'stop\nThe reviewed counts are unreadable: %s\n' "$reviewed"
    return
  fi
  if [[ -z "$now" || "$now" == "0 to import, 0 to add, 0 to change, 0 to destroy" ]]; then
    printf 'stop\nThe re-plan has no changes or no readable counts (%s); check the state by hand.\n' "${now:-none}"
    return
  fi
  if (($(nth "$now" 1) != 0)); then
    printf 'stop\nThe re-plan imports (%s); a retry never imports.\n' "$now"
    return
  fi
  if (($(nth "$now" 2) > $(nth "$want" 2))); then
    printf 'stop\nThe re-plan adds more than reviewed (now: %s; reviewed: %s).\n' "$now" "$want"
    return
  fi
  if (($(nth "$now" 3) > $(nth "$want" 3))); then
    printf 'stop\nThe re-plan changes more than reviewed (now: %s; reviewed: %s).\n' "$now" "$want"
    return
  fi

  local risky others tainted
  risky="$(grep -E '^[[:space:]]*# .* (must be replaced|will be destroyed)$' "$plan" || true)"
  others="$(grep -vE "$tainted_instance" <<<"$risky" | grep -v '^$' || true)"
  if [[ -n "$others" ]]; then
    printf 'stop\nThe re-plan destroys or replaces more than a tainted instance:\n%s\n' "$others"
    return
  fi
  tainted="$(grep -c . <<<"$risky" || true)"
  if (($(nth "$now" 4) != tainted)); then
    printf 'stop\nThe re-plan destroys %s, but only %s tainted instances may be replaced.\n' "$(nth "$now" 4)" "$tainted"
    return
  fi

  printf 'apply\nThe re-plan is inside the reviewed counts (now: %s; reviewed: %s).\n' "$now" "$want"
}

run() {
  local dir="$1" reviewed="$2"
  local tmp="${RUNNER_TEMP:-$(mktemp -d)}"
  local wait="${CAPACITY_RETRY_WAIT_SECONDS:-600}"
  local log="$tmp/apply.log" plan="$tmp/replan.txt"
  local attempt=1 decision

  while true; do
    echo "::group::apply, attempt $attempt"
    if terraform -chdir="$dir" apply -input=false -no-color -lock-timeout=5m tfplan 2>&1 | tee "$log"; then
      echo "::endgroup::"
      return 0
    fi
    echo "::endgroup::"

    decision="$(decide "$log" "$attempt")"
    if [[ "$(head -1 <<<"$decision")" != "retry" ]]; then
      echo "::error::$(sed -n 2p <<<"$decision")"
      grep -E -A3 '^Error:' "$log" | "$here/plan-comment.sh" --redact-only || true
      return 1
    fi
    echo "$(sed -n 2p <<<"$decision") Waiting ${wait}s."
    sleep "$wait"

    rm -f "$dir/tfplan"
    terraform -chdir="$dir" plan -input=false -no-color -lock-timeout=5m \
      -var "availability_domain_offset=$attempt" -out=tfplan
    terraform -chdir="$dir" show -no-color tfplan >"$plan"

    decision="$(decide "$log" "$attempt" "$plan" "$reviewed")"
    if [[ "$(head -1 <<<"$decision")" != "apply" ]]; then
      echo "::error::Refusing the re-plan: $(sed -n 2p <<<"$decision")"
      sed -n '3,$p' <<<"$decision"
      echo "Capacity error:"
      grep -E -A3 '^Error:' "$log" | "$here/plan-comment.sh" --redact-only || true
      echo "Reviewed: $(grep -oE "$counts_pattern" <<<"$reviewed" | head -1 || true)"
      echo "Re-plan:  $(counts_of "$plan")"
      return 1
    fi
    sed -n 2p <<<"$decision"
    attempt=$((attempt + 1))
  done
}

case "${1:-}" in
  decide)
    shift
    decide "$@"
    ;;
  run)
    shift
    run "$@"
    ;;
  *)
    echo "usage: $0 run <root dir> <reviewed counts> | decide <log> <attempts> [<plan> <reviewed>]" >&2
    exit 2
    ;;
esac
