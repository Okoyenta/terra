output "id" {
  description = "Token id."
  value       = cloudflare_account_token.this.id
}

output "value" {
  description = "Token value. Read only for tokens the owner delivers by hand (everyday, global-plan, bootstrap-plan, pages-deploy); R2 tokens reach their consumer through the vault."
  value       = cloudflare_account_token.this.value
  sensitive   = true
}

output "created" {
  description = "When the current token was issued (RFC 3339)."
  value       = time_rotating.this.rfc3339
}

output "rotate_by" {
  description = "When the token is next replaced (RFC 3339)."
  value       = time_rotating.this.rotation_rfc3339
}

output "secret_id" {
  description = "OCID of the vault secret holding R2 credentials, or null."
  value       = length(oci_vault_secret.r2) > 0 ? oci_vault_secret.r2[0].id : null
}
