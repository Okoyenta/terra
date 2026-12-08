# dns

One Cloudflare zone with every record and the two managed zone settings (`always_use_https`,
`min_tls_version`; spec 002 US2). The zone has `prevent_destroy`. Import blocks live in the calling
stack, never here. A precondition on output `record_ids` fails the plan when the live zone holds a
record that is neither in `records` nor in `unmanaged_record_exceptions`, naming each one
(docs/runbook.md#unmanaged-dns).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | >= 5.30 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_dns_record.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/dns_record) | resource |
| [cloudflare_zone.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zone) | resource |
| [cloudflare_zone_setting.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/zone_setting) | resource |
| [cloudflare_dns_records.live](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/data-sources/dns_records) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| account\_id | Cloudflare account that owns the zone. | `string` | n/a | yes |
| records | Every record of the zone, keyed by a readable stable key, values exactly as live (data-model.md Domain.records, Record.*). Names are fully qualified. | <pre>map(object({<br/>    name     = string<br/>    type     = string<br/>    content  = optional(string)<br/>    data     = optional(any)<br/>    ttl      = number<br/>    proxied  = optional(bool)<br/>    priority = optional(number)<br/>    comment  = optional(string)<br/>    tags     = optional(set(string), [])<br/>  }))</pre> | n/a | yes |
| settings | The two zone settings terra manages (data-model.md Domain.settings.always\_use\_https, Domain.settings.min\_tls\_version). No other setting is touched. | <pre>object({<br/>    always_use_https = string<br/>    min_tls_version  = string<br/>  })</pre> | n/a | yes |
| zone\_name | The zone's domain name, lower case (data-model.md Domain.name). | `string` | n/a | yes |
| live\_record\_keys | Leave null to read the zone's live records (normal use). Tests set it to the live keys "<type> <name> <content>", because Terraform cannot mock the data source's nested list. | `list(string)` | `null` | no |
| max\_live\_records | Upper bound on records read for the unmanaged-record guard; keep it above the zone's record count. | `number` | `1000` | no |
| records\_owned\_elsewhere | Fully qualified names routed to a tunnel created outside this module (name => the environment whose tunnel serves it), for example the tunnel hostnames of prod (spec 004 R6) and ssh-uat (spec 005 R12). The unmanaged-record guard accepts a live record at such a name only when it is a CNAME to <uuid>.cfargotunnel.com; anything else there still fails. | `map(string)` | `{}` | no |
| unmanaged\_record\_exceptions | Live records deliberately left out of code, as keys "<type> <name> <content>" (data-model.md Domain.unmanaged\_record\_exceptions). Each needs a row in plan.md Complexity Tracking. | `list(string)` | `[]` | no |
| zone\_type | Cloudflare zone type as it is today (data-model.md Domain.zone\_type). | `string` | `"full"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| name\_servers | Name servers Cloudflare assigned to the zone. |
| record\_ids | Map of record key to record id. |
| zone\_id | The zone id. |
<!-- END_TF_DOCS -->
