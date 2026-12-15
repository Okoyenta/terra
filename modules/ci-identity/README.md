# ci-identity

One non-human OCI identity: a user and a group of the same name, the user's membership, the
user's capabilities limited to the one credential type it uses, its API public keys (private
halves never enter Terraform) or one S3-compatible customer secret key, an optional vault secret
holding that key for pons, mail credentials (spec 012) or registry auth tokens (spec 015) by label with
the last label's credential written to a vault secret, and one tenancy-level policy whose statements can only grant to this
identity's own group (`Allow group GROUP to …`).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |
| time | >= 0.14 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |
| time | 0.14.2 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_api_key.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_api_key) | resource |
| [oci_identity_auth_token.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_auth_token) | resource |
| [oci_identity_customer_secret_key.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_customer_secret_key) | resource |
| [oci_identity_group.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_group) | resource |
| [oci_identity_policy.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_policy) | resource |
| [oci_identity_smtp_credential.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_smtp_credential) | resource |
| [oci_identity_user.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_user) | resource |
| [oci_identity_user_capabilities_management.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_user_capabilities_management) | resource |
| [oci_identity_user_group_membership.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_user_group_membership) | resource |
| [oci_vault_secret.auth_token](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |
| [oci_vault_secret.s3](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |
| [oci_vault_secret.smtp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |
| [time_rotating.customer_secret_key](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/rotating) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| description | What this identity is for and who holds its credential. | `string` | n/a | yes |
| email | Contact email for the user. Identity Domains require one even for robot users; use a +tag of the owner's mailbox. | `string` | n/a | yes |
| name | Name shared by the user, its group and its policy (data-model.md Identity.name). | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |
| tenancy\_ocid | Tenancy OCID; users, groups and policies live at tenancy level. | `string` | n/a | yes |
| api\_public\_keys | API signing public keys (PEM), keyed by file name (data-model.md Identity.api\_public\_keys). Private halves never enter Terraform. | `map(string)` | `{}` | no |
| auth\_token\_secret | Where to write the delivered auth token as a JSON vault secret with the registry login (spec 015 data-model.md Secrets). Requires auth\_tokens. | <pre>object({<br/>    compartment_id    = string<br/>    vault_id          = string<br/>    key_id            = string<br/>    secret_name       = string<br/>    registry          = string<br/>    username          = string<br/>    repository_prefix = string<br/>  })</pre> | `null` | no |
| auth\_tokens | Labels of the auth tokens of this user, at most two; the last one is delivered to auth\_token\_secret. Empty keeps auth tokens off. Never reuse a label (spec 015 data-model.md Token labels). | `list(string)` | `[]` | no |
| customer\_secret\_key | Create one S3-compatible customer secret key for this user (media-storage identities only; data-model.md Identity.customer\_secret\_key). | `bool` | `false` | no |
| policy\_statements | Policy statements for this identity's group, attached at tenancy level. Use the literal token GROUP for the group name. | `list(string)` | `[]` | no |
| rotation\_days | Days after which the customer secret key is replaced in the next reviewed plan. | `number` | `365` | no |
| smtp\_credentials | Labels of the mail (SMTP) credentials of this user, at most two; the last one is delivered to smtp\_secret. Empty keeps SMTP off. Never reuse a label. | `list(string)` | `[]` | no |
| smtp\_secret | Where to write the delivered mail credential as a JSON vault secret (docs/pons/alert-mail.md). Requires smtp\_credentials. | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>    secret_name    = string<br/>    host           = string<br/>    port           = number<br/>    from           = string<br/>  })</pre> | `null` | no |
| vault\_secret | Where to write the customer secret key as a JSON vault secret (contracts/vault-secrets.md). Requires customer\_secret\_key. | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>    secret_name    = string<br/>    endpoint       = string<br/>    bucket         = string<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| api\_key\_fingerprints | Fingerprints of the registered API keys, keyed by file name. |
| auth\_token\_secret\_id | OCID of the vault secret holding the registry login, or null. |
| credential\_types | Credential types the user may use; everything else is off. |
| group\_name | Name of the group the policies are granted to. |
| keys | Every key of this identity with its created and rotate-by dates (FR-030). API keys rotate by PR; their rotate\_by is one year after creation. |
| policy\_statements | The statements as attached (group name substituted). |
| secret\_id | OCID of the vault secret holding the S3 key, or null. |
| smtp\_secret\_id | OCID of the vault secret holding the mail credential, or null. |
| user\_id | OCID of the user. |
<!-- END_TF_DOCS -->
