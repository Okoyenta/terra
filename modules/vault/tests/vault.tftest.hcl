mock_provider "oci" {}

variables {
  env            = "prod"
  compartment_id = "ocid1.compartment.oc1..mockprod"
  tags           = { env = "prod", stack = "bootstrap" }
}

run "virtual_vault_with_software_key" {
  command = plan

  assert {
    condition     = oci_kms_vault.this.vault_type == "DEFAULT"
    error_message = "Vaults must be virtual (data-model.md Vault.type)."
  }

  assert {
    condition     = oci_kms_vault.this.display_name == "prod-vault"
    error_message = "Vault name must be <env>-vault (data-model.md Vault.name)."
  }

  assert {
    condition     = oci_kms_key.secrets.protection_mode == "SOFTWARE" && oci_kms_key.secrets.display_name == "prod-secrets-key"
    error_message = "Master key must be SOFTWARE and named <env>-secrets-key (data-model.md Vault.master key)."
  }
}

run "rejects_unknown_env" {
  command = plan

  variables {
    env = "staging"
  }

  expect_failures = [var.env]
}
