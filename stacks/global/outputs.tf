# Contract: specs/002-global-budget-domains/contracts/global-outputs.md. Other stacks read these
# through terraform_remote_state; nothing here is secret.

output "budget_id" {
  description = "OCID of the tenancy budget."
  value       = module.budget.budget_id
}
