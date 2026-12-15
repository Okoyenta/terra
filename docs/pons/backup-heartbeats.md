# Backup heartbeats: what terra gives pons

Spec 013 (`specs/013-backup-heartbeats`). Changing this is a linked change in both repositories.

## What terra provides

Six secrets in the production vault, readable by the production `pons` identity only (not by servers,
not by `pons-uat-dev`). Each holds:

```json
{"url": "…"}
```

The address of one Better Stack heartbeat. Their ids are in the prod output
`backup_heartbeat_secret_ids`, by key.

| Job (pons) | Key | Secret | Expected | Alert after silence |
|---|---|---|---|---|
| prod MySQL nightly dump | `mysql_prod` | `pons-betterstack-backup-mysql-prod` | once a day | 30 h |
| staging MySQL nightly dump | `mysql_staging` | `pons-betterstack-backup-mysql-staging` | once a day | 30 h |
| prod PostgreSQL nightly dump | `postgres_prod` | `pons-betterstack-backup-postgres-prod` | once a day | 30 h |
| staging PostgreSQL nightly dump | `postgres_staging` | `pons-betterstack-backup-postgres-staging` | once a day | 30 h |
| settings export | `settings_export` | `pons-betterstack-settings-export` | once a week | 8 days |
| restore drill | `restore_drill` | `pons-betterstack-restore-drill` | once a month | 33 days |

Every check starts paused. terra switches each on, one at a time, once its job signals.

## What pons must do

1. Read each secret with the production identity at deploy time, and give each job only its own
   address. An address is a credential: anyone holding it can fake a successful backup. Never write
   one to a repository, a log, or a command line visible in the process list.
2. Send one request to the address **only after the job succeeded**: for a dump, after it is complete
   and uploaded to R2 under a unique name (`ai-backups-prod` is locked for 30 days); for the drill,
   after the restore was checked. A failed run sends nothing.
3. Optionally, on failure, request `<address>/fail` so Better Stack records it. terra promises
   nothing about how fast that alerts; the guaranteed alert is the silence.
4. Keep each job on its cadence. Moving a run time within the grace needs no terra change; a new
   cadence (twice a day, fortnightly) does.
5. Tell terra's owner when a job first signals, so its check can be switched on.
6. After a rotation (runbook `backup-silent`), re-read that secret and confirm the next run's signal.
