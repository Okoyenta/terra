output "policy_statements" {
  description = "Statements granted to the environment's MySQL DB systems."
  value       = oci_identity_policy.this.statements
}
