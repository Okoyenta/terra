# Contract: specs/017-sites-any-domain/contracts/stacks.md, data-model.md "Derived values".

output "domains" {
  description = "Every listed domain => { zone_id, apex, retired, records, registration }, defaults filled in (global adopts these)."
  value       = local.domains
}

output "zone_ids" {
  description = "Every listed zone id, retired domains included, sorted: the zones the everyday Cloudflare token manages (bootstrap)."
  value       = sort([for v in values(local.domains) : v.zone_id])
}

output "wildcards" {
  description = "Domain => { zone_id, apex } for each domain that is not retired: what prod routes to the web proxy on app."
  value       = { for d, v in local.domains : d => { zone_id = v.zone_id, apex = v.apex } if !v.retired }
}

output "accepted_names" {
  description = "Domain => names prod's tunnel holds there: the wildcard, and the domain itself when routed. Retired domains included, so global accepts the records until prod has removed them."
  value       = { for d, v in local.domains : d => concat(["*.${d}"], v.apex ? [d] : []) }
}
