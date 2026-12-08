# Contract: specs/002-global-budget-domains/contracts/global-outputs.md. Other stacks read these
# through terraform_remote_state; nothing here is secret.

output "budget_id" {
  description = "OCID of the tenancy budget."
  value       = module.budget.budget_id
}

output "zone_ids" {
  description = "Map of managed domain name to Cloudflare zone id."
  value       = { for d, m in module.dns : d => m.zone_id }
}

output "domain_names" {
  description = "Sorted list of managed domain names."
  value       = module.domains.domain_names
}

# The permanent uat pieces (spec 005 research R1). Ids only; the uat stack finds them by name.
output "uat_tunnel_id" {
  description = "UUID of the permanent uat tunnel."
  value       = module.uat_tunnel.tunnel_id
}

output "uat_token_secret_id" {
  description = "OCID of server-uat-tunnel-token in uat-vault (never the token)."
  value       = module.uat_tunnel.token_secret_id
}

output "uat_access_secret_id" {
  description = "OCID of pons-access-ci in uat-vault, the uat-ci Access token's credentials (never the value)."
  value       = module.uat_access.ci_secret_id
}
