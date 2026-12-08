# mysql-identity

One tenancy-level policy for an environment's MySQL DB systems acting as resource principals
(spec 006). A DB system attached to a network security group adds itself to the group and
manages its own VNIC, which Oracle documents as mandatory permissions. The policy grants only
those permissions, only to DB systems in the environment's compartment, and only in that
compartment.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | >= 9.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_policy.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| compartment\_id | OCID of the environment's compartment: only DB systems in it match the policy. | `string` | n/a | yes |
| compartment\_path | Policy path of the environment's compartment, where its network and DB systems live, for example ai:prod. | `string` | n/a | yes |
| env | Environment whose MySQL DB systems this policy covers. Only prod has one (constitution IV). | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |
| tenancy\_ocid | Tenancy OCID; the policy lives at tenancy level, like the server identities. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| policy\_statements | Statements granted to the environment's MySQL DB systems. |
<!-- END_TF_DOCS -->
