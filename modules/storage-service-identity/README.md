# storage-service-identity

One tenancy-level policy letting the regional Object Storage service (`objectstorage-<region>`)
carry out object lifecycle rules on an environment's media buckets (spec 007 FR-011). Oracle
refuses to create a lifecycle policy without it. The policy grants `manage objects` only, one
statement per named bucket, only in the environment's compartment.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.16.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_policy.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| bucket\_names | Buckets with lifecycle rules; the service may act on these only (spec 007 FR-011). | `list(string)` | n/a | yes |
| compartment\_path | Policy path of the environment's compartment, where its buckets live, for example ai:prod. | `string` | n/a | yes |
| env | Environment whose media buckets the lifecycle service may act on. Only prod has them today. | `string` | n/a | yes |
| region | Home region identifier, for example eu-frankfurt-1; names the service principal objectstorage-<region>. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |
| tenancy\_ocid | Tenancy OCID; the policy lives at tenancy level, like the other service policies. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| policy\_id | OCID of the lifecycle service policy. |
| policy\_statements | Statements granted to the regional Object Storage service. |
<!-- END_TF_DOCS -->
