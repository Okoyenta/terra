#!/usr/bin/env bash
# Table test of scripts/capacity-retry.sh `decide` (spec 004 research R7, US7). No cloud, no
# Terraform: each case is (apply log, attempts done, re-plan text, reviewed counts) -> decision.
#   usage: bash scripts/tests/capacity-retry.test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../capacity-retry.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

capacity_log='module.server["app"].oci_core_instance.this: Creating...
Error: 500-InternalError, Out of host capacity.
Suggestion: The service for this resource encountered an error. Please contact support for help with service: Core Instance'
other_log='module.tunnel["app"].cloudflare_dns_record.this["@"]: Creating...
Error: failed to make http request: 403 Forbidden'

reviewed='0 to import, 14 to add, 0 to change, 0 to destroy'

# Re-plans, as `terraform show -no-color tfplan` prints them.
plan_tainted='Terraform will perform the following actions:

  # module.server["app"].oci_core_instance.this is tainted, so must be replaced
-/+ resource "oci_core_instance" "this" {
    }

  # module.server["workers"].oci_core_instance.this will be created
  + resource "oci_core_instance" "this" {
    }

Plan: 2 to add, 0 to change, 1 to destroy.'

plan_uat_tainted='Terraform will perform the following actions:

  # module.server["uat"].oci_core_instance.this is tainted, so must be replaced
-/+ resource "oci_core_instance" "this" {
    }

Plan: 14 to add, 0 to change, 1 to destroy.'

plan_fewer_adds='Terraform will perform the following actions:

  # module.server["workers"].oci_core_instance.this will be created
  + resource "oci_core_instance" "this" {
    }

Plan: 4 to add, 0 to change, 0 to destroy.'

plan_more_adds='Terraform will perform the following actions:

Plan: 15 to add, 0 to change, 0 to destroy.'

plan_more_changes='Terraform will perform the following actions:

  # module.network.oci_core_vcn.this will be updated in-place
  ~ resource "oci_core_vcn" "this" {
    }

Plan: 3 to add, 1 to change, 0 to destroy.'

plan_import='Terraform will perform the following actions:

Plan: 1 to import, 3 to add, 0 to change, 0 to destroy.'

plan_other_replace='Terraform will perform the following actions:

  # module.tunnel["app"].cloudflare_zero_trust_tunnel_cloudflared.this must be replaced
-/+ resource "cloudflare_zero_trust_tunnel_cloudflared" "this" {
    }

Plan: 3 to add, 0 to change, 1 to destroy.'

plan_tainted_other='Terraform will perform the following actions:

  # module.tunnel["app"].cloudflare_dns_record.this["@"] is tainted, so must be replaced
-/+ resource "cloudflare_dns_record" "this" {
    }

Plan: 3 to add, 0 to change, 1 to destroy.'

plan_destroy='Terraform will perform the following actions:

  # module.network.oci_core_subnet.this["app"] will be destroyed
  - resource "oci_core_subnet" "this" {
    }

Plan: 3 to add, 0 to change, 1 to destroy.'

plan_no_changes='No changes. Your infrastructure matches the configuration.'

pass=0
fail=0

# case <name> <expected> <log> <attempts done> [<re-plan text> <reviewed>]
case_() {
  local name="$1" want="$2" log="$3" attempts="$4" plan="${5-}" rev="${6-}"
  printf '%s\n' "$log" > "$work/log"
  local args=(decide "$work/log" "$attempts")
  if [[ -n "$plan" ]]; then
    printf '%s\n' "$plan" > "$work/plan"
    args+=("$work/plan" "$rev")
  fi
  local got
  got="$(bash "$script" "${args[@]}" 2>/dev/null | head -1 || true)"
  if [[ "$got" == "$want" ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL $name: want '$want', got '$got'" >&2
  fi
}

# After a failed apply: retry or stop.
case_ "capacity error is retried"            retry "$capacity_log" 1
case_ "capacity error on attempt 2 retried"  retry "$capacity_log" 2
case_ "other error stops"                    stop  "$other_log" 1
case_ "a fourth attempt stops"               stop  "$capacity_log" 3

# After the re-plan: apply only within the reviewed bounds.
case_ "tainted instance replace is applied"  apply "$capacity_log" 1 "$plan_tainted" "$reviewed"
case_ "uat tainted instance is applied"     apply "$capacity_log" 1 "$plan_uat_tainted" "$reviewed"
case_ "fewer adds are applied"               apply "$capacity_log" 1 "$plan_fewer_adds" "$reviewed"
case_ "extra adds are refused"               stop  "$capacity_log" 1 "$plan_more_adds" "$reviewed"
case_ "extra changes are refused"            stop  "$capacity_log" 1 "$plan_more_changes" "$reviewed"
case_ "an import is refused"                 stop  "$capacity_log" 1 "$plan_import" "$reviewed"
case_ "other replace is refused"             stop  "$capacity_log" 1 "$plan_other_replace" "$reviewed"
case_ "tainted non-instance is refused"      stop  "$capacity_log" 1 "$plan_tainted_other" "$reviewed"
case_ "a destroy is refused"                 stop  "$capacity_log" 1 "$plan_destroy" "$reviewed"
case_ "no changes left stops"                stop  "$capacity_log" 1 "$plan_no_changes" "$reviewed"
case_ "unreadable reviewed counts stop"      stop  "$capacity_log" 1 "$plan_tainted" "fourteen"

echo "capacity-retry: $pass passed, $fail failed"
(( fail == 0 ))
