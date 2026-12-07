#!/usr/bin/env bash
# Read-only inventory of everything spec 002 adopts: every zone in the Cloudflare account, all of
# its DNS records, the two zone settings terra manages, each domain's registration settings, and
# (with --tenancy) the OCI budgets that already exist. Writes the JSON of
# specs/002-global-budget-domains/data-model.md "Inventory" to stdout and a counts summary to
# stderr. Changes nothing.
#
#   usage: CLOUDFLARE_API_TOKEN=<read-only token> scripts/cloudflare-inventory.sh <account_id> \
#            [--tenancy <tenancy_ocid>] > inventory.json
#
# The token is read from the environment and piped to curl as a header on stdin (`-H @-`), so it
# never appears in arguments, output or logs (process substitution fails with Windows curl).
# Needs curl and jq (and the OCI CLI for --tenancy).
set -euo pipefail

account_id="${1:?account id required}"
shift
tenancy=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tenancy) tenancy="${2:?tenancy OCID required}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ "$account_id" =~ ^[0-9a-f]{32}$ ]] || { echo "account id must be 32 hex characters" >&2; exit 2; }
[[ -n "${CLOUDFLARE_API_TOKEN:-}" ]] || { echo "CLOUDFLARE_API_TOKEN is not set" >&2; exit 2; }
command -v jq >/dev/null || { echo "jq is required" >&2; exit 2; }

api="https://api.cloudflare.com/client/v4"

# GET a path; print the JSON body. Fails on transport errors; API errors are left to the caller.
cf_get() {
  printf 'Authorization: Bearer %s\n' "$CLOUDFLARE_API_TOKEN" | curl -sS --fail-with-body --max-time 60 \
    -H @- \
    -H 'Content-Type: application/json' \
    "${api}$1"
}

# GET every page of a list endpoint; print one JSON array of all results.
cf_get_all() {
  local path="$1" sep page=1 pages=1 body
  sep=$([[ "$path" == *\?* ]] && echo '&' || echo '?')
  local out='[]'
  while (( page <= pages )); do
    body="$(cf_get "${path}${sep}page=${page}&per_page=${2:-50}")"
    if [[ "$(jq -r '.success' <<<"$body")" != "true" ]]; then
      echo "API error on ${path}: $(jq -c '.errors' <<<"$body")" >&2
      exit 1
    fi
    out="$(jq -c --argjson acc "$out" '$acc + .result' <<<"$body")"
    pages="$(jq -r '.result_info.total_pages // 1' <<<"$body")"
    page=$((page + 1))
  done
  echo "$out"
}

zones_json="$(cf_get_all "/zones?account.id=${account_id}" 50)"

zones_out='[]'
while IFS= read -r zone; do
  zid="$(jq -r '.id' <<<"$zone")"
  zname="$(jq -r '.name' <<<"$zone")"

  records="$(cf_get_all "/zones/${zid}/dns_records" 1000 | jq -c '[.[] | {
      id, name, type,
      content: (.content // null),
      data: (.data // null),
      ttl, proxied: (.proxied // null),
      priority: (.priority // null),
      comment: (.comment // null),
      tags: (.tags // []),
      settings: (.settings // {})
    }] | sort_by(.type, .name, .content)')"

  settings='{}'
  for s in always_use_https min_tls_version; do
    body="$(cf_get "/zones/${zid}/settings/${s}")"
    settings="$(jq -c --arg k "$s" --argjson b "$body" '. + {($k): (if $b.success then $b.result.value else null end)}' <<<"$settings")"
  done

  # Registrar "registrations" API (the older registrar/domains endpoint reached end of life on
  # 2026-09-27 and returns no settings). A domain not at Cloudflare Registrar ("Domain not found")
  # reads as null. privacy_mode is "off" or "redaction"; status should be "active".
  reg_body="$(cf_get "/accounts/${account_id}/registrar/registrations/${zname}" || true)"
  [[ -n "$reg_body" ]] || reg_body='{}'
  registration="$(jq -c 'if (.success // false) and (.result != null)
      then {auto_renew: .result.auto_renew, locked: .result.locked,
            privacy_mode: .result.privacy_mode, status: .result.status, expires_at: .result.expires_at}
      else null end' <<<"$reg_body" 2>/dev/null || echo null)"

  zones_out="$(jq -c \
    --argjson z "$zone" --argjson r "$records" --argjson s "$settings" --argjson g "$registration" \
    '. + [{id: $z.id, name: $z.name, type: $z.type, status: $z.status,
           settings: $s, registration: $g, records: $r}]' <<<"$zones_out")"
done < <(jq -c '.[]' <<<"$zones_json")

budgets='null'
if [[ -n "$tenancy" ]]; then
  # The CLI nests the command (budgets budget budget) and prints nothing at all for an empty list.
  if raw="$(oci budgets budget budget list --compartment-id "$tenancy" --all --target-type ALL)"; then
    [[ -n "$raw" ]] || raw='{"data":[]}'
    budgets="$(jq -c '[.data[]? | {id, display_name: ."display-name"}]' <<<"$raw")"
  else
    echo "OCI budget listing failed; budgets not checked." >&2
  fi
fi

jq -n --arg taken_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg account_id "$account_id" \
  --argjson zones "$zones_out" --argjson budgets "$budgets" \
  '{taken_at: $taken_at, account_id: $account_id, zones: ($zones | sort_by(.name)), oci_budgets: $budgets}' \
  | tee >(jq -r '
      (.zones | length) as $z
      | ([.zones[].records | length] | add // 0) as $r
      | "zones: \($z)\nrecords: \($r)\nsettings: \($z * 2)\nexpected_imports (zones + records + settings): \($z + $r + $z * 2)\nregistrations not at Cloudflare Registrar: \([.zones[] | select(.registration == null) | .name] | join(", "))\noci budgets: \(.oci_budgets // "not checked" | if type == "array" then length else . end)"
    ' >&2)
