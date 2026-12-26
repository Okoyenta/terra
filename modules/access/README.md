# access

The Cloudflare Access gate of one environment (spec 004): a reusable policy `<env>-people` (the
owner's email) and `<env>-ci` (a non-identity policy for the service token `<env>-ci`). The
token's client id and secret are stored only in the vault as `pons-access-ci`, and its expiry is
alerted. Each Access application (in `modules/tunnel`) refers to these policies by id.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| cloudflare | >= 5.30 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |
| oci | 10.1.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_notification_policy.token_expiry](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/notification_policy) | resource |
| [cloudflare_zero_trust_access_policy.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zero_trust_access_policy) | resource |
| [cloudflare_zero_trust_access_service_token.ci](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zero_trust_access_service_token) | resource |
| [oci_vault_secret.ci](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| account\_id | Cloudflare account that owns the policies and the service token. | `string` | n/a | yes |
| env | Environment: prod, uat or dev. Names are <env>-people and <env>-ci. | `string` | n/a | yes |
| owner\_email | The owner's email: the only person Access admits, and where the token-expiry alert goes. | `string` | n/a | yes |
| tags | Freeform tags for the vault secret; must include `env` and `stack`. | `map(string)` | n/a | yes |
| vault | Where the CI token's credentials are stored for pons: the environment's compartment, vault and key. | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>  })</pre> | n/a | yes |
| service\_token\_duration | Lifetime of the CI service token (data-model.md Access, service token: 8760h, one year). | `string` | `"8760h"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| ci\_client\_id | Client id of the CI service token (not secret). |
| ci\_secret\_id | OCID of the vault secret pons-access-ci holding the CI token's credentials. |
| policy\_ids | Reusable Access policy ids: people (owner's email) and ci (service token). |
<!-- END_TF_DOCS -->
