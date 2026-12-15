# Data Model: Backup Heartbeats (spec 013)

## Backup check (`module.backup_heartbeat["<key>"]` → `betteruptime_heartbeat` + `oci_vault_secret`)

| Key | Watches | Severity | period | grace | Alert after | Secret |
|---|---|---|---|---|---|---|
| `mysql_prod` | production main database (MySQL) nightly dump | CRITICAL | 86400 | 21600 | 30 h | `pons-betterstack-backup-mysql-prod` |
| `mysql_staging` | staging main database nightly dump | WARNING | 86400 | 21600 | 30 h | `pons-betterstack-backup-mysql-staging` |
| `postgres_prod` | production AI database (PostgreSQL) nightly dump | CRITICAL | 86400 | 21600 | 30 h | `pons-betterstack-backup-postgres-prod` |
| `postgres_staging` | staging AI database nightly dump | WARNING | 86400 | 21600 | 30 h | `pons-betterstack-backup-postgres-staging` |
| `settings_export` | weekly settings export | WARNING | 604800 | 86400 | 8 d | `pons-betterstack-settings-export` |
| `restore_drill` | monthly restore drill | WARNING | 2678400 | 172800 | 33 d | `pons-betterstack-restore-drill` |

period and grace are in seconds. Common to all six:

| Field | Value | Rule |
|---|---|---|
| name | `<SEVERITY> backup-silent <name> managed_by=terra env=prod stack=prod role=backup` | FR-006; names in research R5 |
| email | true; sms, call, push, critical_alert false | FR-003 |
| paused | `!lookup(var.backup_heartbeats_enabled, key, false)` | default paused (FR-004); one key changes one check (FR-005) |
| url (computed) | the check's address | never output; written to its secret (FR-008, FR-009) |
| secret content | BASE64 of `{"url": "<address>"}`, inside `sensitive()` | as spec 009 |
| secret tags | `env=prod`, `role=backup`, `stack=prod`, `managed_by=terra` | constitution X |
| key | fixed; renaming replaces the check and changes its address | needs a `moved` block |

**States** (per check): `paused` (created) → `up` (switched on, signals arriving) → `down` (period +
grace without a signal; owner emailed) → `up` (signal arrives; resolves by itself). A hand pause is
drift. Replacement → new `url` → new secret version, same secret id.

## Switches — `backup_heartbeats_enabled` (prod)

`map(bool)`, default `{}` (a key left out is off). Validation: every key is one of `mysql_prod`,
`mysql_staging`, `postgres_prod`, `postgres_staging`, `settings_export`, `restore_drill`, so a
misspelt key is a plan error (research R4).

## Allowance — `betterstack_free_heartbeats` (prod)

number, default 10, validation 1–100. Precondition on output `backup_heartbeat_secret_ids`:
`1 (monitoring) + 6 <= betterstack_free_heartbeats`.

## Output — `backup_heartbeat_secret_ids`

`map(string)`: key → secret OCID. Never an address.
