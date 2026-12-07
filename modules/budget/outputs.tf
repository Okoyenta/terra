output "budget_id" {
  description = "OCID of the budget."
  value       = oci_budget_budget.this.id
}

output "alert_rule_ids" {
  description = "Alert rule OCIDs keyed by alert name."
  value       = { for k, r in oci_budget_alert_rule.this : k => r.id }
}
