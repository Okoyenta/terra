# Proof: prod main database (spec 006)

To be recorded by the owner after each apply (tasks T010, T049, T050). Applies run from `main`
through CI. Times are UTC. Secret contents, the account email and keys are left out: no step below
prints the admin password, and none needs it (the connection check reads the greeting MySQL sends
before any login).

## Part 1: bootstrap (PR 1; T009, T010)

| Step | Run | Expected | Actual |
|---|---|---|---|
| bootstrap apply: `pons` policy gains `pons-mysql-admin`; `<env>-servers-policy` gains `where target.secret.name = 'server-*'` | 48144578010 | 0 added, policies changed in place, 0 destroyed | 0 added, 4 changed, 0 destroyed |
| OCI accepted the `'server-*'` condition (research R8 verify; else the fallback name list) | 48144578010 | accepted | accepted (the apply succeeded with it) |
| uat create from `main`; `ssh-uat` through Access (the uat server read `server-uat-tunnel-token` at first boot under the narrowed rule) | 48144847304 | shell on `uat-uat` | That uat (19:40) never got its tunnel: a brief DNS failure at boot stopped the boot script before the token read (fixed by #45). uat recreated from #45's branch (run 48175396678): `GetSecretBundle` 200 by the instance principal at 22:24:34 UTC; owner shell on `uat-uat` (host key `SHA256:rzznCq9O…` matched the server's console) |

## Part 2: prod (PR 2; T048, T049)

| # | Check (quickstart.md §4) | Expected | Actual |
|---|---|---|---|
| 0 | No other free MySQL system in the tenancy before the apply (T048) | none | none in any of the 6 compartments (OCI CLI, 2026-12-08) |
| 1 | `apply.yml` root `prod` | 4 added, 0 changed, 0 destroyed | see "First prod applies" below |
| 2 | `oci mysql db-system get`: `deletion-policy` | `is-delete-protected: true`, `final-backup: REQUIRE_FINAL_BACKUP`, `automatic-backup-retention: RETAIN` | as expected; state ACTIVE |
| 3 | Same read: shape, storage, address, NSGs, window | `MySQL.Free`, 50 GB, `10.10.2.20`, the `mysql` NSG only, `sun 05:00`, no public address | as expected; version 26.10.0, not highly available, tags env/role/stack/managed_by |
| 4 | Greeting check from `app` over Access SSH | a line with the MySQL version | `connected`, `26.10.0-cloud … caching_sha2_password`, exit 0 |
| 5 | Greeting check from `workers` | a line with the MySQL version | `connected`, `26.10.0-cloud … caching_sha2_password`, exit 0 |
| 6 | Greeting check from `uat-uat` (uat created from `main`, then destroyed) | timeout, exit 124, no output | no output, exit 124 (uat from #45's branch, 2026-12-08) |
| 7 | `mysql` NSG rules; prod route tables and gateways | one ingress rule, TCP 3306 from `db-client`; no DRG, peering or internet gateway | one rule: ingress TCP 3306 from `prod-nsg-db-client`. Route tables target only the NAT and service gateways |
| 8 | pons credential: `get-secret-bundle-by-name pons-mysql-admin --query 'data."version-number"'` | `1` (content not printed) | |
| 9 | uat credential: the same call | `404 NotAuthorizedOrNotFound` | |
| 10 | `oci monitoring alarm list`: `prod-mysql-storage` | WARNING, query `> 70`, destination `prod-alerts`; metric name confirmed (research R9) | WARNING, enabled, `DbVolumeUtilization[5m]{…}.max() > 70`; the metric exists in `oci_mysql_database` |
| 11 | Next prod plan (or `drift.yml`) | no changes | `drift.yml` run 48157342856: global and prod clean; #45's prod plan: no changes |

Verify items settled at the apply (research R2, R5, R9, R10): record each one's outcome here, and
any fallback taken with its follow-up PR.

| Item | Outcome |
|---|---|
| R2 `data_storage` block accepted on the free shape | accepted |
| R5 retention 1 day, PITR off, deletion protection on the free shape | no backup policy may be set at creation (#42); Oracle's own: enabled, 1 day. Deletion protection accepted |
| R9 storage metric `DbVolumeUtilization` | confirmed |
| R10 `customer_contacts` accepted | accepted |

### First prod applies

| Run | Change | Result |
|---|---|---|
| 48145903610 | #40, 4 to add | 2 added (password, vault secret `pons-mysql-admin`). DB system refused: `400-InvalidParameter … Cannot specify backup policy with 'CreateDbSystem' operation for an Always Free DB system` |
| 48147572125 | #42 (no backup policy), 2 to add | DB system `prod-mysql` created but went **FAILED** after 2 minutes. Its CREATE_DBSYSTEM work request: "Authorization failed or requested resource not found … required IAM policies". No data, no charge |
| 48151024160 | #43 bootstrap, 1 to add | `prod-mysql-dbsystems-policy` added: the DB system itself (`mysqldbsystem` principal) may update NSG members and create/associate its VNIC in `ai:prod` (Oracle's mandatory policies for NSGs) |
| — | Orphan cleanup (owner-approved, OCI CLI) | Terraform had not kept the FAILED system in state, so the plan was 2 to add, not a replace. The system was deleted directly: deletion protection off, final backup skipped (OCI cannot back up a FAILED system), then deleted |
| 48155454420 | #44, 2 to add | 2 added: `prod-mysql` ACTIVE after 7m14s, alarm `prod-mysql-storage` |

## Part 3: later

| Event | Date | Result |
|---|---|---|
| First Oracle maintenance in the window; `drift.yml` after it (SC-001) | | |
| dev brief: greeting check from the dev server times out (spec 006 User Story 4) | | |
