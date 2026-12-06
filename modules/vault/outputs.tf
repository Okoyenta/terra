output "vault_id" {
  description = "OCID of the vault."
  value       = oci_kms_vault.this.id
}

output "key_id" {
  description = "OCID of the master key used to encrypt the vault's secrets."
  value       = oci_kms_key.secrets.id
}

output "management_endpoint" {
  description = "Management endpoint of the vault."
  value       = oci_kms_vault.this.management_endpoint
}
