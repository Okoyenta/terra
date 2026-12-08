# Quickstart: validate the prod main database

## 1. Before merge (any machine, no cloud)

```bash
pre-commit run --all-files          # fmt, validate, tflint, trivy (incl. TERRA-OCI-009), terraform-docs
scripts/run-tests.sh                # modules/mysql, stacks/prod, bootstrap/server-identity tests
trivy config .trivy/fixtures/mysql-unprotected   # must report TERRA-OCI-009 failures
```

Expected:
- all tests pass;
- the fixture fails on version set, protection off, ignore list incomplete, and HeatWave cluster.

On a scratch branch, remove each guard in turn: protection, `ignore_changes`, the `mysql`-only NSG,
a tag, and the 70% threshold. Each removal must fail a test or trivy (SC-008).

## 2. PR plans

- **bootstrap PR**: no adds or destroys. Policies change in place: `pons` gains
  `pons-mysql-admin`, and `<env>-servers-policy` gains `where target.secret.name = 'server-*'`.
- **prod PR**: `4 to add, 0 to change, 0 to destroy`. The password shows only as
  `(sensitive value)`. The `allow-destroy` guard says "Nothing in prod is destroyed or replaced."

## 3. After the bootstrap apply

1. Run `uat.yml` (create) from `main`. The uat server reaches `ssh-uat`, which proves it still reads
   `server-uat-tunnel-token` under the narrowed rule.
2. Keep uat up for step 4.3, or destroy it and recreate it later.

## 4. After the prod apply (owner; record everything in `docs/proofs/0006-prod-mysql.md`)

1. **Protection and settings** (OCI CLI, read only):
   `oci mysql db-system get --db-system-id <mysql_id>`. Expect:
   - `deletion-policy.is-delete-protected: true` and `final-backup: REQUIRE_FINAL_BACKUP`;
   - `shape-name: MySQL.Free`, `data-storage-size-in-gbs: 50`;
   - `maintenance.window-start-time: sun 05:00`;
   - `ip-address: 10.10.2.20`;
   - `nsg-ids` = the `mysql` NSG only;
   - no public address.
2. **Prod servers connect**: over Access SSH to `app`, then `workers`:

   ```bash
   timeout 5 bash -c 'exec 3<>/dev/tcp/10.10.2.20/3306; head -c 128 <&3' | strings
   ```

   Expect a line with the MySQL version (the greeting). No login, no password.
3. **uat cannot connect**: the same command on `uat-uat` exits after 5 seconds with no output
   (exit 124). Destroy uat afterwards.
4. **Outside cannot connect**: step 1 shows no public address. `oci network nsg rules list` for
   `mysql` shows one ingress rule, from `db-client`, port 3306. Prod's route tables have no DRG or
   peering target, and the VCN has no internet gateway.
5. **Secret readers**:
   - With the pons key:

     ```bash
     oci secrets secret-bundle get-secret-bundle-by-name --vault-id <prod-vault> \
       --secret-name pons-mysql-admin --query 'data."version-number"'
     ```

     Expect `1`. Do not print the content.
   - With the uat key, the same call: expect `404 NotAuthorizedOrNotFound`.
6. **Alarm**: `oci monitoring alarm list` shows `prod-mysql-storage` with severity WARNING, a query
   `> 70`, and the `prod-alerts` destination.
7. **No drift**: the next prod plan (or `drift.yml`) shows no changes.

## 5. Later (not blocking this brief)

- The first provider upgrade: the drift check stays empty (SC-001). Note the date in the proof.
- pons logs in with the secret and creates the databases and users (pons brief).
- The dev brief repeats step 4.3 from the dev server.
