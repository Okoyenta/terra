output "user_id" {
  description = "OCID of the user."
  value       = oci_identity_user.this.id
}

output "group_name" {
  description = "Name of the group the policies are granted to."
  value       = oci_identity_group.this.name
}

output "policy_statements" {
  description = "The statements as attached (group name substituted)."
  value       = length(oci_identity_policy.this) > 0 ? oci_identity_policy.this[0].statements : []
}

output "api_key_fingerprints" {
  description = "Fingerprints of the registered API keys, keyed by file name."
  value       = { for k, v in oci_identity_api_key.this : k => v.fingerprint }
}

output "keys" {
  description = "Every key of this identity with its created and rotate-by dates (FR-030). API keys rotate by PR; their rotate_by is one year after creation."
  value = concat(
    [for k, v in oci_identity_api_key.this : {
      kind      = "oci-api-key"
      name      = k
      created   = v.time_created
      rotate_by = try(timeadd(v.time_created, "8760h"), null)
    }],
    [for i, v in oci_identity_customer_secret_key.this : {
      kind      = "oci-customer-secret-key"
      name      = v.display_name
      created   = time_rotating.customer_secret_key[i].rfc3339
      rotate_by = time_rotating.customer_secret_key[i].rotation_rfc3339
    }],
  )
}

output "secret_id" {
  description = "OCID of the vault secret holding the S3 key, or null."
  value       = length(oci_vault_secret.s3) > 0 ? oci_vault_secret.s3[0].id : null
}
