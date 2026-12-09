# storage

Private OCI Object Storage buckets for app files, reached through the S3-compatible API (spec 007).
Every bucket is private, on the Standard tier, with auto-tiering and events off. A bucket can keep
previous versions and delete them a set number of days after they stop being current; every bucket
abandons uploads left unfinished. One storage alarm sums every bucket in the compartment. The module
creates no user, key or share link: the S3 keys are bootstrap's and reach pons through the vault.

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
| [oci_monitoring_alarm.storage](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/monitoring_alarm) | resource |
| [oci_objectstorage_bucket.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/objectstorage_bucket) | resource |
| [oci_objectstorage_object_lifecycle_policy.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/objectstorage_object_lifecycle_policy) | resource |
| [oci_objectstorage_namespace.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/objectstorage_namespace) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alarm\_topic\_id | Notification topic the storage alarm sends to (spec 007 FR-016). | `string` | n/a | yes |
| buckets | Buckets keyed by a short name. serves is the app environment (prod or staging); previous\_version\_days, when set, deletes previous versions that many days after they stop being current and needs versioning. | <pre>map(object({<br/>    name                  = string<br/>    serves                = string<br/>    versioning            = bool<br/>    previous_version_days = optional(number)<br/>  }))</pre> | n/a | yes |
| compartment\_id | Compartment of the buckets and the alarm; the alarm sums every bucket in it. | `string` | n/a | yes |
| env | Environment of the compartment the buckets live in: prod, uat or dev. Names the alarm <env>-media-storage. | `string` | n/a | yes |
| region | Region identifier, for example eu-frankfurt-1, for the S3-compatible endpoint. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `role = media`, `managed_by = terra` and, on buckets, `serves` are added by the module. | `map(string)` | n/a | yes |
| abort\_multipart\_days | Days after which an upload left unfinished is abandoned in every bucket. Its parts count against the free allowance but not in the alarm's metric (spec 007 FR-010a). | `number` | `7` | no |
| storage\_alarm\_gb | Total stored GiB in the compartment at which the warning alarm fires; below the free 20 GiB. | `number` | `15` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alarm\_id | OCID of the storage alarm. |
| bucket\_names | Bucket name per key, for example { prod = "ai-media-prod", staging = "ai-media-staging" }. |
| namespace | The tenancy's Object Storage namespace. |
| s3\_endpoint | S3-compatible endpoint; clients use path-style addressing and the region id as signing region. |
| settings | What each bucket keeps and removes, and the alarm query; read by the stack tests and the proofs, never secret. |
<!-- END_TF_DOCS -->
