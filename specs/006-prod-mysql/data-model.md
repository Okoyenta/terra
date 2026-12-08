# Data Model: Prod Main Database

These are the entities this brief creates or changes, their fields, rules and relationships.
Research references are to `research.md`.

## Main database (`oci_mysql_mysql_db_system.this`, in `modules/mysql`)

| Field | Value | Rule / source |
|---|---|---|
| display_name | `prod-mysql` | constitution naming `<env>-<role>` |
| compartment | `ai/prod` | looked up by name (spec 003 R8) |
| shape_name | `MySQL.Free` | R2; validated equal to `MySQL.Free` |
| data_storage_size_in_gb | 50 | R2; fixed |
| data_storage.is_auto_expand_storage_enabled | false | R2 (verify) |
| is_highly_available | false | free systems are standalone |
| availability_domain | first sorted AD | R2; in `ignore_changes` |
| subnet | prod `data` (10.10.2.0/24) | FR-002 |
| nsg_ids | `[mysql]` only | FR-002, FR-011 |
| ip_address | `10.10.2.20` = `cidrhost(data cidr, 20)` | R3; set once |
| hostname_label | `mysql` | R3 |
| admin_username | `dbadmin` | R7 |
| admin_password | `random_password.admin.result` | R7; in `ignore_changes` |
| mysql_version | never set | FR-007; in `ignore_changes`; TERRA-OCI-009 |
| configuration_id | never set | in `ignore_changes` |
| deletion_policy | protected, `REQUIRE_FINAL_BACKUP`, `RETAIN` | FR-006, R5 |
| backup_policy | not set: Oracle refuses one on an Always Free system; its own automatic backups apply | FR-010, R5 (settled 2026-12-08) |
| maintenance.window_start_time | `var.maintenance_window_start` = `sun 05:00` | FR-008, R6 |
| customer_contacts | owner email | R10 (verify) |
| freeform_tags | `env=prod`, `role=mysql`, `stack=prod`, `managed_by=terra` | FR-019 |

**Lifecycle**: `ignore_changes = [mysql_version, configuration_id, admin_password, availability_domain]`.

**States**:
- CREATING → ACTIVE.
- Provider maintenance moves it ACTIVE → UPDATING → ACTIVE inside the window, with no plan change.
- DELETING is impossible while protection is on. Turning protection off is itself a reviewed,
  labelled change.

## Admin password (`random_password.admin`)

| Field | Value |
|---|---|
| length | 30 |
| min_upper / min_lower / min_numeric / min_special | 2 each |
| override_special | `-_.!#%+=` |

**Rotation**: `apply.yml` with `replace = module.mysql.random_password.admin` creates a new secret
version. pons's playbook then moves the database to it (R7). The value is never an output.

## Admin secret (`oci_vault_secret.admin`)

| Field | Value |
|---|---|
| secret_name | `pons-mysql-admin` |
| vault / key | `prod-vault` / `prod-secrets-key` (looked up, spec 004 R4) |
| content | base64 JSON `{"username":"dbadmin","password":"…"}` |
| description | names the database and `docs/runbook.md#mysql-admin-rotate` |
| freeform_tags | `env=prod`, `role=mysql`, `stack=prod`, `managed_by=terra` |

**Readers**:
- pons, by name (bootstrap `pons_secret_names`);
- the terra CI credentials that own it.

**Refused**: servers (narrowed to `server-*`, R8), uat, dev, and people.

## Storage alarm (`oci_monitoring_alarm.storage`)

| Field | Value |
|---|---|
| display_name | `prod-mysql-storage` |
| namespace | `oci_mysql_database` |
| query | `DbVolumeUtilization[5m]{resourceId = "<db id>"}.max() > 70` (R9, verify) |
| severity | `WARNING` |
| pending_duration / repeat | `PT5M` / `PT24H` |
| destinations | `prod-alerts` topic (spec 004) |
| body | `WARNING: prod-mysql storage over 70% of 50 GB. Runbook: docs/runbook.md#mysql-storage` |
| freeform_tags | the four tags |

## Unchanged entities this brief relies on

| Entity | From | Relationship |
|---|---|---|
| `mysql` NSG, ingress TCP 3306 from `db-client` | spec 003 | the database's only security group |
| `db-client` NSG, members `app` and `workers` | specs 003, 004 | the only allowed clients |
| `data` subnet, emptied default security list | spec 003 | the database's subnet |
| `prod-alerts` topic | spec 004 | the alarm's destination |
| `prod-vault`, `prod-secrets-key` | spec 001 | hold the admin secret |
| `allow-destroy` guard | spec 003 | blocks a delete or replace in a PR plan |

## Changed entities (bootstrap)

| Entity | Change |
|---|---|
| `var.pons_secret_names` | add `pons-mysql-admin` |
| `modules/server-identity` policy | `read secret-bundles … where target.secret.name = 'server-*'` (R8, verify) |

## Outputs (prod stack, new)

| Output | Value | Consumer |
|---|---|---|
| `mysql_endpoint` | `{ host = "10.10.2.20", port = 3306 }` | pons group vars (apps, Keycloak, Kill Bill) |
| `mysql_admin_secret_id` | the OCID of `pons-mysql-admin` | pons, which reads the value with its own credential |
| `mysql_id` | the DB system OCID | proofs, and pons's `mysqld_exporter` target lookup |

## Counts

- **prod PR**: 4 to add (`random_password`, DB system, vault secret, alarm), 0 to change, 0 to
  destroy.
- **bootstrap PR**: 0 to add, 2 or more policies changed in place (the `pons` policy, and the
  `prod`/`uat`/`dev` server policies that exist), 0 to destroy.
