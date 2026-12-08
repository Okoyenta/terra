# Contract: `modules/mysql`

This module creates one managed MySQL free system with its admin secret and its storage alarm. It
configures no provider. It needs `oracle/oci` and `hashicorp/random`, and the root pins both.

## Inputs

| Name | Type | Required | Validation | Description |
|---|---|---|---|---|
| `env` | `string` | yes | `^(prod\|uat\|dev)$` | Environment name, used in display names and tags |
| `compartment_id` | `string` | yes | starts with `ocid1.compartment.` | Compartment of the DB system, secret and alarm |
| `availability_domain` | `string` | yes | non-empty | AD for the system; ignored after creation |
| `subnet_id` | `string` | yes | starts with `ocid1.subnet.` | The data subnet |
| `subnet_cidr` | `string` | yes | `can(cidrhost(v, 20))` | Used to derive the fixed address |
| `host_number` | `number` | no (20) | 2–254 | Host part of the fixed address |
| `nsg_ids` | `list(string)` | yes | exactly 1 element | Only the `mysql` NSG |
| `maintenance_window_start` | `string` | no (`"sun 05:00"`) | R6 regex | Weekly UTC start of the 2-hour window |
| `backup_window_start` | `string` | no (`"04:00"`) | `^([01][0-9]\|2[0-3]):[0-5][0-9]$` | Daily UTC start of the backup window |
| `vault` | `object({compartment_id, vault_id, key_id})` | yes | — | Where the admin secret goes (same shape as `modules/access`) |
| `alarm_topic_id` | `string` | yes | starts with `ocid1.onstopic.` | Storage alarm destination |
| `storage_alarm_percent` | `number` | no (70) | 50–95 | Storage alarm threshold |
| `contact_email` | `string` | yes | contains `@` | Oracle maintenance notices |
| `tags` | `map(string)` | yes | has `env` and `stack` | Merged with `role = "mysql"` and `managed_by = "terra"` |

There is deliberately no input for shape, storage, version, configuration, high availability or
password: they are fixed in the module (FR-001, FR-007, FR-013).

## Outputs

| Name | Sensitive | Value |
|---|---|---|
| `id` | no | DB system OCID |
| `endpoint` | no | `{ host, port }` |
| `admin_secret_id` | no | OCID of `pons-mysql-admin` |
| `nsg_ids` | no | The DB system's NSGs (only `mysql`), so the stack's tests can prove the wiring |
| `alarm_ids` | no | `{ storage = … }` |

No output carries the password or the secret content. A test asserts this by output names, and by
checking that no output value equals the mock password.

## Guarantees (asserted by `modules/mysql/tests/mysql.tftest.hcl` and TERRA-OCI-009)

1. The shape is `MySQL.Free` with 50 GB, not highly available, and auto-expand is not on.
2. `nsg_ids` is exactly the input. There is no public address, because the resource has no such
   argument and no `oci_core_public_ip` exists (TERRA-OCI-002).
3. `deletion_policy`: `is_delete_protected = true` and `final_backup = "REQUIRE_FINAL_BACKUP"`.
4. `mysql_version` and `configuration_id` are null, and the lifecycle ignores the four names
   (TERRA-OCI-009).
5. The maintenance window equals the input. A bad value (`"sunday 5am"`) fails validation.
6. `ip_address == cidrhost(subnet_cidr, host_number)`.
7. The secret is named `pons-mysql-admin`, and its decoded content has keys `username` and
   `password`, with the password equal to the database's.
8. The alarm query names the system's id, the threshold is `> 70`, the severity is `WARNING`, the
   destination is the topic, and the body names `#mysql-storage`.
9. Every resource with tags carries `env`, `role = "mysql"`, `stack` and `managed_by = "terra"`.

## TERRA-OCI-009 (`.trivy/checks/mysql_protected.rego`, severity CRITICAL)

It denies:
- an `oci_mysql_mysql_db_system` that sets `mysql_version`;
- any `oci_mysql_heat_wave_cluster`;
- any resource whose type starts with `mysql_` (for example `mysql_user`, `mysql_database`,
  `mysql_grant`), and any `provider "mysql"` block. This enforces FR-004: databases, users and
  grants inside MySQL belong to pons.

Trivy's raw input has no nested blocks (research R4, settled). So deletion protection is asserted by
`modules/mysql/tests` (run `protection`), and the four `lifecycle.ignore_changes` names by
`scripts/tests/mysql-lifecycle.test.sh`.

The fixture `.trivy/fixtures/mysql-unprotected/main.tf` must trigger every deny. 
