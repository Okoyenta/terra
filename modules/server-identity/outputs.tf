output "dynamic_group_name" {
  description = "Name of the dynamic group."
  value       = oci_identity_dynamic_group.this.name
}

output "policy_statements" {
  description = "Statements granted to the environment's servers."
  value       = oci_identity_policy.this.statements
}
