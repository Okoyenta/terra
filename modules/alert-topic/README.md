# alert-topic

One OCI Notifications topic with one email subscription: the destination for terra's alarms.
The subscription stays pending until the owner confirms it from the email.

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
| [oci_ons_notification_topic.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/ons_notification_topic) | resource |
| [oci_ons_subscription.email](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/ons_subscription) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| compartment\_id | OCID of the compartment that holds the topic. | `string` | n/a | yes |
| email | Address that receives the alarms; the subscription must be confirmed from the email. | `string` | n/a | yes |
| name | Topic name, for example bootstrap-alerts. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| topic\_id | OCID of the notification topic. |
<!-- END_TF_DOCS -->
