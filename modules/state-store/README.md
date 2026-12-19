# state-store

A private, versioned OCI Object Storage bucket for Terraform state, with a storage alarm
(severity `WARNING`, runbook `docs/runbook.md#state-store-growth`). Only the three names in
data-model.md are accepted. Access is granted by bucket-name policy conditions in `bootstrap`,
never by compartment-wide rights.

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
| [oci_monitoring_alarm.storage](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/monitoring_alarm) | resource |
| [oci_objectstorage_bucket.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/objectstorage_bucket) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alarm\_topic\_id | OCID of the notification topic the storage alarm sends to. | `string` | n/a | yes |
| compartment\_id | OCID of the `terraform` compartment that holds the state stores. | `string` | n/a | yes |
| name | Bucket name: one of terraform-state, terraform-state-bootstrap, terraform-state-uat (data-model.md State store.name). | `string` | n/a | yes |
| namespace | Object Storage namespace of the tenancy. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |
| alarm\_threshold\_bytes | Stored bytes above which the storage alarm fires (state is a few KB; default 1 GiB). | `number` | `1073741824` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| id | Bucket id. |
| name | Bucket name. |
<!-- END_TF_DOCS -->
