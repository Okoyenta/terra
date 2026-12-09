# Quickstart: validate the prod media stores

## 1. Before merge (any machine, no cloud)

```bash
pre-commit run --all-files     # fmt, validate, tflint, trivy (incl. TERRA-OCI-001), terraform-docs
scripts/run-tests.sh           # modules/storage, modules/storage-service-identity, stacks/prod, bootstrap
```

Expected: everything passes, with no new high or critical trivy findings.

On a scratch branch, remove each guard in turn and confirm a test or trivy fails (SC-008):
- `NoPublicAccess`;
- prod versioning;
- the 30-day rule, or a change to its days;
- the 7-day unfinished-upload rule on either bucket;
- staging getting versioning or a version rule;
- the alarm threshold;
- a tag;
- the prod key's `OBJECT_VERSION_DELETE` exclusion.

## 2. PR plans

- **bootstrap PR**: `1 to add, 1 to change, 0 to destroy`. The add is
  `prod-objectstorage-lifecycle-policy`, with one statement per media bucket; the change is
  `app-storage-prod`'s policy, in place.
- **prod PR**: `5 to add, 0 to change, 0 to destroy`. No sensitive output. The `allow-destroy`
  guard reports nothing destroyed.

## 3. Apply order

1. bootstrap (`identity-apply`);
2. prod (`apply.yml`, counts `5/0/0`).

If prod's apply fails on the lifecycle policy with an authorisation error, apply research R6's
fallback statement in a bootstrap follow-up PR.

## 4. After the prod apply

The owner runs these steps and records everything in `docs/proofs/0007-prod-media-storage.md`.

1. **Settings** (owner profile, read only):
   - `oci os bucket get -bn ai-media-prod --fields approximateSize`: expect
     `public-access-type: NoPublicAccess`, `versioning: Enabled`, `storage-tier: Standard`,
     `auto-tiering: Disabled`, and the tags.
   - Same for `ai-media-staging`, with `versioning: Disabled`.
   - `oci os object-lifecycle-policy get -bn ai-media-prod`: exactly two enabled rules,
     `previous-object-versions` `DELETE` `30 DAYS`, and `multipart-uploads` `ABORT` `7 DAYS`.
   - `oci os object-lifecycle-policy get -bn ai-media-staging`: only the `multipart-uploads`
     `ABORT` `7 DAYS` rule.
   - **Path** (spec FR-005): `oci network route-table get` for prod's app subnet. The rule for
     "All … Services In Oracle Services Network" targets the service gateway (`service_gateway_id`
     output), and no route targets an internet gateway.
2. **Keys** (`PONS_PROFILE=<pons> scripts/media-proof.sh`): every row passes.
   - Own bucket: list, put, get and delete are allowed.
   - Other bucket: list, get, put and delete are denied, both directions.
   - Versioning changes are denied for both keys. ACL changes are denied or not offered
     (research R10).
   - With the prod key: overwrite and delete keep versions; restore by copy works; deleting by
     version id is denied.
   - No key appears in the terminal output.
3. **Anonymous and other identities** (`scope-proof.yml`):
   - the everyday-plan job's anonymous step: listing `ai-media-prod` and `ai-media-staging` is
     denied;
   - the `uat` and `dev-operator` jobs: reading `pons-media-prod-s3` and `pons-media-staging-s3`
     is denied. Servers are covered by spec 006's `server-*` narrowing and its proof. terra's own
     CI credentials can read prod secrets and are not counted, as in spec 006 FR-015.
4. **Plan is empty**: the next `plan` and the weekly drift check show no change (SC-001).
5. **Alarm**: `oci monitoring alarm list -c <prod>`: `prod-media-storage`, WARNING, `prod-alerts`,
   with the 15 GiB query.
   - After the proof file exists for a few hours, compare the alarm query's value in Metrics
     Explorer with the sum of both buckets' `approximateSize` (research R7 verify).
6. **Day 32 follow-up**: list `proof/` versions in `ai-media-prod`. The proof's previous versions
   are gone (SC-004), and the result goes in the proof file.

## 5. Not done here

- pons's app configuration;
- media backups to R2;
- the Cloudflare download cache.
