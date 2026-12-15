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
    [for label, smtp in oci_identity_smtp_credential.this : {
      kind      = "oci-smtp-credential"
      name      = smtp.description
      created   = smtp.time_created
      rotate_by = try(timeadd(smtp.time_created, "8760h"), null)
    }],
    [for label, t in oci_identity_auth_token.this : {
      kind      = "oci-auth-token"
      name      = t.description
      created   = t.time_created
      rotate_by = try(timeadd(t.time_created, "8760h"), null)
    }],
  )
}

output "credential_types" {
  description = "Credential types the user may use; everything else is off."
  value = [for type, on in {
    api              = oci_identity_user_capabilities_management.this.can_use_api_keys
    auth-token       = oci_identity_user_capabilities_management.this.can_use_auth_tokens
    console-password = oci_identity_user_capabilities_management.this.can_use_console_password
    s3               = oci_identity_user_capabilities_management.this.can_use_customer_secret_keys
    smtp             = oci_identity_user_capabilities_management.this.can_use_smtp_credentials
  } : type if on]
}

output "secret_id" {
  description = "OCID of the vault secret holding the S3 key, or null."
  value       = length(oci_vault_secret.s3) > 0 ? oci_vault_secret.s3[0].id : null
}

output "smtp_secret_id" {
  description = "OCID of the vault secret holding the mail credential, or null."
  value       = length(oci_vault_secret.smtp) > 0 ? oci_vault_secret.smtp[0].id : null
}

output "auth_token_secret_id" {
  description = "OCID of the vault secret holding the registry login, or null."
  value       = length(oci_vault_secret.auth_token) > 0 ? oci_vault_secret.auth_token[0].id : null
}
