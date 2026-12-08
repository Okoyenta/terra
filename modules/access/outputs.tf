# Ids only: the client secret never leaves the vault (spec 004 FR-015, FR-025).

output "policy_ids" {
  description = "Reusable Access policy ids: people (owner's email) and ci (service token)."
  value = {
    people = cloudflare_zero_trust_access_policy.this["people"].id
    ci     = cloudflare_zero_trust_access_policy.this["ci"].id
  }
}

output "ci_client_id" {
  description = "Client id of the CI service token (not secret)."
  value       = cloudflare_zero_trust_access_service_token.ci.client_id
}

output "ci_secret_id" {
  description = "OCID of the vault secret pons-access-ci holding the CI token's credentials."
  value       = oci_vault_secret.ci.id
}
