# compartment

One OCI compartment, protected from deletion (`enable_delete = false`) and tagged
`managed_by = "terra"`. Used by `bootstrap` for `ai`, `ai/prod`, `ai/uat`, `ai/dev` and
`terraform`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 10.1.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_compartment.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_compartment) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| description | Human-readable description shown in the console. | `string` | n/a | yes |
| name | Compartment name, lowercase letters, digits and hyphens (for example `prod`). | `string` | n/a | yes |
| parent\_id | OCID of the parent compartment (the tenancy OCID for a top-level compartment). | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| id | OCID of the compartment. |
| name | Name of the compartment. |
<!-- END_TF_DOCS -->
