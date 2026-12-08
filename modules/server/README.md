# server

One Arm server (spec 004): `VM.Standard.A1.Flex`, the latest Ubuntu 24.04 aarch64 image, no public
IP, the legacy metadata endpoint off, in-transit encryption on, and the monitoring agent on. Its
first-boot script does one thing: read the tunnel token from the vault with the server's own
identity and start `cloudflared` (constitution VII; no credential is ever in boot data). It also
creates the server's alarms: `down` (CRITICAL), `cpu` and `memory` (WARNING), each naming its
runbook entry. Used unchanged by prod, uat and dev; sizes come from the stack's `servers` list.

Instances ignore later image, boot-data, SSH-key and availability-domain changes, so a new image
or a capacity retry never replaces a running server.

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
| [oci_core_instance.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_instance) | resource |
| [oci_monitoring_alarm.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/monitoring_alarm) | resource |
| [oci_core_images.ubuntu_arm](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_images) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alarm\_topic\_id | OCID of the notification topic the server's alarms send to. | `string` | n/a | yes |
| availability\_domain | Availability domain name to create the server in. Ignored after creation, so a capacity retry that moved it never shows as drift (research R3, R7). | `string` | n/a | yes |
| boot\_gb | Boot volume in GB (data-model.md Servers list.boot\_gb): whole, 50 to 200 (OCI's minimum boot volume is 50 GB). Boot volumes can grow but never shrink. | `number` | n/a | yes |
| compartment\_id | OCID of the environment's compartment. | `string` | n/a | yes |
| env | Environment the server belongs to: prod, uat or dev. | `string` | n/a | yes |
| memory\_gb | Memory in GB (data-model.md Servers list.memory\_gb): whole, from ocpus to 64 x ocpus (the A1.Flex ratio). | `number` | n/a | yes |
| nsg\_ids | Network security group OCIDs for the VNIC (internal always; db-client when the entry says so). | `list(string)` | n/a | yes |
| ocpus | Arm cores (data-model.md Servers list.ocpus): whole, 1 to 4. | `number` | n/a | yes |
| region | Region identifier, used by the boot step to reach the vault. | `string` | n/a | yes |
| role | Server role, the key of its entry in the stack's servers list (data-model.md Servers list.key); also the role tag. | `string` | n/a | yes |
| ssh\_public\_keys | Public SSH keys for the ubuntu user at first boot only; after that pons owns keys (research R9). | `list(string)` | n/a | yes |
| subnet\_id | OCID of the private subnet the server's VNIC goes in. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `role` and `managed_by = terra` are added by the module. | `map(string)` | n/a | yes |
| token\_secret\_id | OCID of the vault secret that holds this server's tunnel token. The boot step reads it with the instance identity; the token itself is never passed in (constitution VII). | `string` | n/a | yes |
| alarm\_thresholds | Mean CPU and memory use (percent over 15 minutes) above which the WARNING alarms fire (research R10). | <pre>object({<br/>    cpu_percent    = optional(number, 80)<br/>    memory_percent = optional(number, 90)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alarm\_ids | Alarm OCIDs keyed down, cpu, memory. |
| boot\_data | The first-boot script (base64). Holds only the region and the token secret's OCID, never a credential (tests assert it). |
| id | OCID of the server. |
| name | Display name, <env>-<role>. |
| private\_ip | Private IP of the server's primary VNIC. |
| role | The server's role. |
| settings | What the server was planned with (sizes, placement, groups, tags), for review and stack tests. Nothing secret. |
<!-- END_TF_DOCS -->
