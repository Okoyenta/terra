# mail-alarms

Six alarms on OCI Email Delivery for alert mail (spec 012): one warns about sending volume before the
free allowance can run out, five report mail that did not arrive. They go to a notification topic, never
through the mail service they watch.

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
| [oci_monitoring_alarm.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/monitoring_alarm) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alarm\_topic\_id | Notification topic the alarms go to. It must not depend on the mail service they watch. | `string` | n/a | yes |
| compartment\_id | OCID of the compartment that holds the mail sender; its metrics are there, and so are the alarms. | `string` | n/a | yes |
| env | Environment name; prefixes each alarm's name. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `role` and `managed_by` are added by the module. | `map(string)` | n/a | yes |
| volume\_limit | Emails in 24 hours at which the owner is warned. 96 a day for 31 days is the last value under the 3,000 free emails a month. | `number` | `80` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alarm\_ids | Alarm OCIDs by key (volume, hard-bounced, soft-bounced, suppressed, blocked, complaint). |
| destinations | Topics each alarm goes to, by key; read by the stack tests. |
<!-- END_TF_DOCS -->
