# alert-mail

One sending subdomain on OCI Email Delivery, its DKIM key and one approved sender, for alerts only
(spec 012). It returns the SPF, DKIM and DMARC records for `modules/dns`; it creates no DNS record, no
credential and no alarm.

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
| [oci_email_dkim.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/email_dkim) | resource |
| [oci_email_email_domain.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/email_email_domain) | resource |
| [oci_email_sender.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/email_sender) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| compartment\_id | OCID of the compartment that holds the sending domain and the sender. | `string` | n/a | yes |
| dkim\_selector | Name of the signing key, for example terra-202612. A new key needs a new name. | `string` | n/a | yes |
| domain | The sending domain: a subdomain of zone\_name used for nothing else, because the zone itself may have mail and an SPF record of its own. | `string` | n/a | yes |
| sender | The one approved sender address, on the sending domain. Mail from any other address is refused. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `role` and `managed_by` are added by the module. | `map(string)` | n/a | yes |
| zone\_name | The DNS zone the sending domain is inside, for example example.com. | `string` | n/a | yes |
| spf\_include | Oracle's SPF include for the region's continent (Email Delivery docs, Configuring SPF). | `string` | `"eu.rp.oracleemaildelivery.com"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| dns\_records | The three sender-check records (SPF, DKIM, DMARC), in the shape modules/dns takes. There is no MX: the subdomain receives no mail. |
| email\_domain\_id | OCID of the sending domain. |
| sender | The approved sender address. |
<!-- END_TF_DOCS -->
