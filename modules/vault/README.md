# vault

One virtual OCI Vault (`<env>-vault`) with one software-protected AES master key
(`<env>-secrets-key`) in an environment's compartment. Both are Always Free. Deleting a vault is
scheduled (at least 7 days) and can be cancelled: see `docs/runbook.md#vault-deletion`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_kms_key.secrets](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/kms_key) | resource |
| [oci_kms_vault.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/kms_vault) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| compartment\_id | OCID of the environment's compartment. | `string` | n/a | yes |
| env | Environment the vault belongs to: prod, uat or dev (data-model.md Vault.name). | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| key\_id | OCID of the master key used to encrypt the vault's secrets. |
| management\_endpoint | Management endpoint of the vault. |
| vault\_id | OCID of the vault. |
<!-- END_TF_DOCS -->
