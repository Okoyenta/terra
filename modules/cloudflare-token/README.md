# cloudflare-token

One account-owned Cloudflare API token issued by bootstrap's token-creator credential, with
permission groups looked up by name. Optionally writes the token as R2 S3 credentials
(access key id = token id, secret = SHA-256 of the token value) into an OCI vault secret for
pons.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| cloudflare | >= 5.30 |
| oci | >= 9.0 |
| time | >= 0.14 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |
| oci | 10.1.0 |
| time | 0.14.2 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_account_token.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/account_token) | resource |
| [oci_vault_secret.r2](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |
| [time_rotating.this](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/rotating) | resource |
| [cloudflare_account_api_token_permission_groups_list.all](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/data-sources/account_api_token_permission_groups_list) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| account\_id | Cloudflare account id; tokens are account-owned, not tied to a person (data-model.md Cloudflare token.owner). | `string` | n/a | yes |
| name | Token name: everyday, global-plan, bootstrap-plan, r2-backup-prod, r2-backup-staging or pages-deploy (data-model.md Cloudflare token.name). | `string` | n/a | yes |
| policies | Allow-policies: permission group names (looked up by name) and the resources they apply to (data-model.md Cloudflare token.policies). Set `all_zones = true` instead of `resources` for every zone of the account: Cloudflare only accepts that nested under the account. | <pre>list(object({<br/>    permission_groups = list(string)<br/>    resources         = optional(map(string), {})<br/>    all_zones         = optional(bool, false)<br/>  }))</pre> | n/a | yes |
| tags | Freeform tags for the vault secret; must include `env` and `stack`. | `map(string)` | n/a | yes |
| permission\_group\_ids | Optional map of permission group name to id. Leave null to look the ids up by name (normal use); set it to pin ids. | `map(string)` | `null` | no |
| rotation\_days | Days after which the token is replaced in the next reviewed plan (data-model.md Cloudflare token.rotation). | `number` | `365` | no |
| vault\_secret | When set, write the token as R2 S3 credentials into this vault secret (contracts/vault-secrets.md; data-model.md Cloudflare token.delivery). | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>    secret_name    = string<br/>    endpoint       = string<br/>    bucket         = string<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| created | When the current token was issued (RFC 3339). |
| id | Token id. |
| rotate\_by | When the token is next replaced (RFC 3339). |
| secret\_id | OCID of the vault secret holding R2 credentials, or null. |
| value | Token value. Read only for tokens the owner delivers by hand (everyday, global-plan, bootstrap-plan, pages-deploy); R2 tokens reach their consumer through the vault. |
<!-- END_TF_DOCS -->
