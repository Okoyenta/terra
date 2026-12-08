# mysql

The company's main database (spec 006): one MySQL HeatWave Always Free system (`MySQL.Free`, 50 GB
fixed, standalone) in the environment's private data subnet, at a fixed address, in the `mysql`
NSG only. Deletion protection is on, with a required final backup. `mysql_version`,
`configuration_id`, `admin_password` and `availability_domain` are ignored after creation, so
Oracle's upgrades never show as a change or force a rebuild. Upgrades run in the weekly
maintenance window (`sun 05:00` UTC by default).

terra creates the admin account only. Its password is generated here and stored only in the vault
as `pons-mysql-admin` (and in state); pons reads it to create every database and user. A storage
alarm warns at 70% of the 50 GB. Rotation: `docs/runbook.md#mysql-admin-rotate`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |
| random | >= 3.7 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |
| random | 3.9.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_monitoring_alarm.storage](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/monitoring_alarm) | resource |
| [oci_mysql_mysql_db_system.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/mysql_mysql_db_system) | resource |
| [oci_vault_secret.admin](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |
| [random_password.admin](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alarm\_topic\_id | Notification topic the storage alarm sends to (FR-017). | `string` | n/a | yes |
| availability\_domain | Availability domain of the DB system. Ignored after creation, so a change in the region's AD list never proposes a rebuild (research R2, R4). | `string` | n/a | yes |
| compartment\_id | Compartment of the DB system, its admin secret and its alarm. | `string` | n/a | yes |
| contact\_email | Where Oracle sends maintenance and upgrade notices for the DB system (research R10). | `string` | n/a | yes |
| env | Environment: prod, uat or dev. Names are <env>-mysql and <env>-mysql-storage. | `string` | n/a | yes |
| nsg\_ids | Network security groups of the DB system: exactly one, the mysql NSG (FR-002, FR-011). | `list(string)` | n/a | yes |
| subnet\_cidr | IPv4 range of the data subnet, used to derive the fixed address (research R3). | `string` | n/a | yes |
| subnet\_id | The private data subnet the DB system sits in (FR-002). | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `role = mysql` and `managed_by = terra` are added by the module. | `map(string)` | n/a | yes |
| vault | Where the admin secret pons-mysql-admin goes: the environment's compartment, vault and key. | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>  })</pre> | n/a | yes |
| backup\_window\_start | Daily start of the 30-minute backup window, UTC, HH:MM; before the maintenance window (research R5). | `string` | `"04:00"` | no |
| host\_number | Host part of the DB system's fixed address within the subnet; set once at creation (research R3). | `number` | `20` | no |
| maintenance\_window\_start | Weekly start of the 2-hour maintenance window, UTC, as '<day> <HH:MM>' in lower case (FR-008, research R6). The default is 06:00 in Lagos and Saturday night in the US. | `string` | `"sun 05:00"` | no |
| storage\_alarm\_percent | Storage use, in percent of the fixed 50 GB, at which the warning alarm fires (FR-017). | `number` | `70` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| admin\_secret\_id | OCID of the vault secret pons-mysql-admin (the id, never the value). |
| alarm\_ids | Alarm OCIDs by kind. |
| endpoint | Private address and port of the DB system, for pons (FR-003). |
| id | OCID of the DB system. |
| nsg\_ids | NSGs the DB system is in: only the mysql NSG (FR-002). Lets the stack's tests prove the wiring. |
<!-- END_TF_DOCS -->
