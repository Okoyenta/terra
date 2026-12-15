# Contract: what pons gets and must do (becomes `docs/pons/backup-heartbeats.md`)

Changing this is a linked change in both repositories.

## What terra provides

Six secrets in `prod-vault`, readable by the production `pons` identity only (not servers, not
`pons-uat-dev`). Each holds `{"url": "<address>"}`. Ids in prod output `backup_heartbeat_secret_ids`.

| Job (pons) | Secret | Expected | Alert after silence |
|---|---|---|---|
| prod MySQL nightly dump | `pons-betterstack-backup-mysql-prod` | once a day | 30 h |
| staging MySQL nightly dump | `pons-betterstack-backup-mysql-staging` | once a day | 30 h |
| prod PostgreSQL nightly dump | `pons-betterstack-backup-postgres-prod` | once a day | 30 h |
| staging PostgreSQL nightly dump | `pons-betterstack-backup-postgres-staging` | once a day | 30 h |
| settings export | `pons-betterstack-settings-export` | once a week | 8 days |
| restore drill | `pons-betterstack-restore-drill` | once a month | 33 days |

## What pons must do

1. Read each secret with the production identity at deploy time; give each job only its own address.
   Never write an address to a repository, a log or a command line visible in process lists.
2. Send one request to the address **only after the job succeeded** (dump complete and uploaded with
   a unique name to R2; drill restored and checked). A failed run sends nothing.
3. Optionally, on failure, request `<address>/fail` so Better Stack records the failure (its timing
   is not promised by terra).
4. Keep each job on its cadence. Moving the run time within the grace needs no terra change; a new
   cadence does.
5. Tell terra's owner when a job first signals, so its check can be switched on.
6. After a rotation, re-read the secret and confirm the next run's signal.
