# server-identity

A dynamic group `<env>-servers` containing every instance in an environment's compartment, and
one policy letting those instances read secret bundles in that compartment only, where the
environment's vault lives. Servers can never read another environment's secrets.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 10.0.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_dynamic_group.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_dynamic_group) | resource |
| [oci_identity_policy.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| compartment\_id | OCID of the environment's compartment; every instance in it is a member (data-model.md Dynamic group.matching rule). | `string` | n/a | yes |
| compartment\_path | Policy path of the environment's compartment, for example ai:prod. | `string` | n/a | yes |
| env | Environment whose servers this identity covers: prod, uat or dev (data-model.md Dynamic group.name). | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |
| tenancy\_ocid | Tenancy OCID; dynamic groups and their policy live at tenancy level. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| dynamic\_group\_name | Name of the dynamic group. |
| policy\_statements | Statements granted to the environment's servers. |
<!-- END_TF_DOCS -->
