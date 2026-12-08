# Proof: prod main database (spec 006)

To be recorded by the owner after each apply (tasks T010, T049, T050). Applies run from `main`
through CI. Times are UTC. Secret contents, the account email and keys are left out: no step below
prints the admin password, and none needs it (the connection check reads the greeting MySQL sends
before any login).

## Part 1: bootstrap (PR 1; T009, T010)

| Step | Run | Expected | Actual |
|---|---|---|---|
| bootstrap apply: `pons` policy gains `pons-mysql-admin`; `<env>-servers-policy` gains `where target.secret.name = 'server-*'` | | 0 added, policies changed in place, 0 destroyed | |
| OCI accepted the `'server-*'` condition (research R8 verify; else the fallback name list) | | accepted | |
| uat create from `main`; `ssh-uat` through Access (the uat server read `server-uat-tunnel-token` at first boot under the narrowed rule) | | shell on `uat-uat` | |

## Part 2: prod (PR 2; T048, T049)

| # | Check (quickstart.md §4) | Expected | Actual |
|---|---|---|---|
| 0 | No other free MySQL system in the tenancy before the apply (T048) | none | |
| 1 | `apply.yml` root `prod` | 4 added, 0 changed, 0 destroyed | |
| 2 | `oci mysql db-system get`: `deletion-policy` | `is-delete-protected: true`, `final-backup: REQUIRE_FINAL_BACKUP`, `automatic-backup-retention: RETAIN` | |
| 3 | Same read: shape, storage, address, NSGs, window | `MySQL.Free`, 50 GB, `10.10.2.20`, the `mysql` NSG only, `sun 05:00`, no public address | |
| 4 | Greeting check from `app` over Access SSH | a line with the MySQL version | |
| 5 | Greeting check from `workers` | a line with the MySQL version | |
| 6 | Greeting check from `uat-uat` (uat created from `main`, then destroyed) | timeout, exit 124, no output | |
| 7 | `mysql` NSG rules; prod route tables and gateways | one ingress rule, TCP 3306 from `db-client`; no DRG, peering or internet gateway | |
| 8 | pons credential: `get-secret-bundle-by-name pons-mysql-admin --query 'data."version-number"'` | `1` (content not printed) | |
| 9 | uat credential: the same call | `404 NotAuthorizedOrNotFound` | |
| 10 | `oci monitoring alarm list`: `prod-mysql-storage` | WARNING, query `> 70`, destination `prod-alerts`; metric name confirmed (research R9) | |
| 11 | Next prod plan (or `drift.yml`) | no changes | |

Verify items settled at the apply (research R2, R5, R9, R10): record each one's outcome here, and
any fallback taken with its follow-up PR.

| Item | Outcome |
|---|---|
| R2 `data_storage` block accepted on the free shape | |
| R5 retention 1 day, PITR off, deletion protection on the free shape | |
| R9 storage metric `DbVolumeUtilization` | |
| R10 `customer_contacts` accepted | |

## Part 3: later

| Event | Date | Result |
|---|---|---|
| First Oracle maintenance in the window; `drift.yml` after it (SC-001) | | |
| dev brief: greeting check from the dev server times out (spec 006 User Story 4) | | |
