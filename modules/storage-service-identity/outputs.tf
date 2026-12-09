output "policy_id" {
  description = "OCID of the lifecycle service policy."
  value       = oci_identity_policy.this.id
}

output "policy_statements" {
  description = "Statements granted to the regional Object Storage service."
  value       = oci_identity_policy.this.statements
}
