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
