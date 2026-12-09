# Research: Prod Media Storage

Decisions for spec 007. Items marked **verify** are confirmed at the first plan or apply; each has
a fallback. Sources: Oracle's Object Storage docs ([metrics](https://docs.oracle.com/en-us/iaas/Content/Object/Reference/objectstoragemetrics.htm),
[lifecycle](https://docs.oracle.com/iaas/Content/Object/Tasks/usinglifecyclepolicies_topic-To_create_a_lifecycle_policy_rule.htm),
[lifecycle overview](https://docs.cloud.oracle.com/iaas/Content/Object/Tasks/usinglifecyclepolicies.htm)),
the `oracle/oci` provider docs, and this repository (specs 001, 003, 006; `bootstrap/identities.tf`;
`scripts/scope-proof.sh`).

## R1. What already exists

**Decision**: Reuse spec 001's media-storage identities unchanged except for R4.
- `bootstrap/identities.tf` already defines `app-storage-prod` and `app-storage-staging`. Each has
  `read buckets` and `manage objects` only on its own bucket name in `ai:prod`, no API key, and one
  customer secret key.
- Each key is in the prod vault as `pons-media-prod-s3` / `pons-media-staging-s3`. The JSON holds
  `access_key_id`, `secret_access_key`, `endpoint` and `bucket`. pons may read both
  (`pons_secret_names`).
- The everyday prod credential manages `object-family`, `alarms` and `ons-family` in `ai:prod`.

**Rationale**: Spec 001 made bootstrap the only place for users, policies and keys. This brief
only creates what the keys point at.

**Alternatives**: The build guide's `storage` module that also makes the user and key was rejected.
It would put identity resources in a stack and contradicts spec 001 FR-011/FR-015.

## R2. Buckets

**Decision**: Use `oci_objectstorage_bucket`, one per entry of a `buckets` map, in a new
`modules/storage`. Both buckets get the same settings except versioning:
- `access_type = "NoPublicAccess"`;
- `storage_tier = "Standard"`;
- `auto_tiering = "Disabled"`;
- `object_events_enabled = false`;
- no `kms_key_id`, so encryption uses Oracle-managed keys;
- no replication.

The namespace comes from `data "oci_objectstorage_namespace"`.

**Rationale**:
- These are free settings.
- Auto-tiering would move files to Infrequent Access, which has retrieval fees and minimum-retention
  fees. That breaks the 0 USD rule.
- A vault key adds a dependency and no protection beyond Oracle-managed encryption at this scale.

**Alternatives**:
- One bucket with prefixes per environment was rejected: an IAM condition on prefix is weaker, and
  constitution IV requires separate buckets.

## R3. Versioning values

**Decision**:
- prod: `versioning = "Enabled"`;
- staging: `versioning = "Disabled"`, the provider's value for a bucket never versioned.

Turning prod's versioning off would show as `"Suspended"`. The module test and the input
validation refuse it for any bucket with a cleanup period.

**verify**: Some provider versions report `Disabled` on a never-versioned bucket and may diff
against the default. If the first plan after apply is not empty, set the reported value explicitly.

## R4. The prod key must not delete previous versions

**Decision**: Narrow `app-storage-prod`'s object rule in bootstrap to:

`Allow group GROUP to manage objects in compartment ai:prod where all {target.bucket.name = 'ai-media-prod', request.permission != 'OBJECT_VERSION_DELETE'}`

**Rationale**:
- Oracle splits deleting a specific previous version (`OBJECT_VERSION_DELETE`) from deleting the
  current object (`OBJECT_DELETE`). A delete without a version id only adds a delete marker and
  keeps the old version.
- Removing the version right makes the 30-day history hold even against a leaked prod key. The app
  loses nothing it needs: overwrite, delete, list and read are unchanged. Restores need read and
  create only.
- This is a narrowing, allowed by spec FR-006. It is recorded in the spec as FR-007a.

**verify**: at the bootstrap plan and in the proof (quickstart §4):
- OCI must accept `!=` on `request.permission` in a `manage objects` statement.
- The S3 `DeleteObject` call with `versionId` must be refused.
- **Fallback**: list the permissions explicitly:
  `{OBJECT_INSPECT, OBJECT_READ, OBJECT_CREATE, OBJECT_OVERWRITE, OBJECT_DELETE}` with the same
  bucket condition. Keep the existing `read buckets` statement.

**Alternatives**:
- A retention rule (WORM) was rejected: Oracle does not allow retention rules on a versioned
  bucket, and a rule would block legitimate deletes.
- Leaving the gap was rejected: the history would then fail exactly when a key is stolen.

## R5. The cleanup rules

**Decision**: one `oci_objectstorage_object_lifecycle_policy` per bucket.

Every bucket gets the **unfinished-upload rule** (spec FR-010a):
- `name = "abort-unfinished-uploads"`;
- `target = "multipart-uploads"`;
- `action = "ABORT"`;
- `time_amount = 7`, `time_unit = "DAYS"`;
- `is_enabled = true`.

`ai-media-prod` also gets the **version rule**:
- `name = "delete-previous-versions"`;
- `target = "previous-object-versions"`;
- `action = "DELETE"`;
- `time_amount = 30`, `time_unit = "DAYS"`;
- `is_enabled = true`;
- no object name filter.

Staging gets only the unfinished-upload rule.

**Rationale**: Oracle counts the time for previous versions from when the version stops being
current, which is the spec's wording. Oracle runs the deletion itself, a few times a day, at day
boundaries in UTC. Hence SC-004's "within a few days".

**Alternatives**:
- Leaving unfinished uploads to the runbook was rejected (analysis G1). Oracle's `StoredBytes`
  metric excludes the parts of uploads that are neither committed nor aborted, so the 15 GiB alarm
  cannot see them, yet they count against the free allowance. The rule is free; 7 days is ample for
  any real upload to finish.

## R6. The storage service needs its own permission

**Decision**: Add a policy in bootstrap through a new small module, `modules/storage-service-identity`
(same shape as `modules/mysql-identity`). It is named `prod-objectstorage-lifecycle-policy` and has
one statement:

`Allow service objectstorage-${var.region} to manage objects in compartment ai:prod where target.bucket.name = '<bucket>'`, one statement for each of `ai-media-prod` and `ai-media-staging`

**Rationale**:
- Oracle refuses to create a lifecycle policy unless the regional Object Storage service principal
  may act on the bucket.
- Scoping it to the two buckets that have rules is the narrowest form.
- Bootstrap is the only place for policies (spec 001), so this lands in PR 1, before prod.

**verify**: at the prod apply, OCI must accept the lifecycle policy with the bucket-scoped
statement. **Fallback** is Oracle's documented form, `Allow service objectstorage-<region> to manage
object-family in compartment ai:prod`, still confined to the prod compartment.

**Outcome (2026-12-09)**: OCI refused the bucket-scoped form. The first prod apply (run
48320159736) created the buckets and the alarm, but both lifecycle policies failed with
`400-InsufficientServicePermissions`. The fallback is in place: #49 changed the policy to
`Allow service objectstorage-<region> to manage object-family in compartment ai:prod`, bootstrap
applied it (run 48322527725), and the prod re-apply created both lifecycle policies (run
48322833961). `ai:prod` holds only the media buckets; the state stores are in the `terraform`
compartment.

**Alternatives**:
- Putting the policy in the prod stack was rejected: the everyday credential has no identity
  rights (spec 001 FR-011).

## R7. Storage alarm

**Decision**: One `oci_monitoring_alarm` in the storage module, `prod-media-storage`:
- namespace `oci_objectstorage`;
- `metric_compartment_id` = prod's compartment;
- query `StoredBytes[1h].grouping().sum() > 16106127360` (15 GiB);
- `severity = "WARNING"`, `pending_duration = "PT5M"`, repeat every 24 h;
- destination `prod-alerts`;
- body naming `docs/runbook.md#media-storage`.

**Rationale**:
- `StoredBytes` is emitted once an hour per bucket. Oracle advises an alarm interval no shorter
  than the emission period, so `[1h]` holds about one point per bucket.
- `grouping()` merges every bucket in the compartment, and `sum()` adds them, so any bucket added
  to prod later counts too.
- The threshold is in GiB, Oracle's unit for the free 20 GB.
- An empty bucket emits nothing, which is correct: nothing is stored.

**verify**: after data exists, compare the metric with the summed `approximate-size` of both
buckets (`oci os bucket get --fields approximateSize`). Check two things:
- the sum is not doubled by two points in one window;
- kept previous versions are counted.

**Fallback**: `StoredBytes[1h].groupBy(resourceID).max()` with the same threshold, so any one
bucket past 15 GiB alarms. Record the weaker guard in the runbook.

**Alternatives**:
- A tenancy-wide alarm including the state stores was rejected. It needs metric rights in the
  `terraform` compartment, which the everyday credential lacks. The state stores already have 1 GiB
  alarms (spec 001), so the spec's FR-016 was narrowed to the prod compartment.

## R8. Requests over the free 50,000 a month

**Decision**: No alarm. The tenancy budget's 1 USD alert (spec 002) is the guard. The overage price
is fractions of a cent per 10,000 requests, so passing 1 USD would take millions of extra requests.

## R9. Outputs and handover

**Decision**: The prod stack gains three outputs:
- `media_buckets`, a map `{ prod = "ai-media-prod", staging = "ai-media-staging" }`;
- `media_s3_endpoint`, `https://<namespace>.compat.objectstorage.<region>.oraclecloud.com`;
- `object_storage_namespace`.

No key is an output: pons reads keys from the vault secrets, which already carry the endpoint and
bucket.

A prod stack test asserts the bucket names equal the names baked into bootstrap's secrets, so the
two cannot drift apart.

**Rationale**: S3 clients for OCI need path-style addressing and the region id as the signing
region. pons configures that from these outputs and the secret (linked pons work).

## R10. Proofs without a person seeing a key

**Decision**: Add a new script, `scripts/media-proof.sh`. The owner runs it on their laptop, as
spec 001 does for pons.
- It reads both vault secrets with the pons OCI profile into shell variables. They are never
  echoed, never written to disk, and passed to the `aws` CLI v2 through environment variables only.
- It reads bucket settings and the lifecycle policy with the owner's OCI profile.
- It prints a pass/fail table.

The cases:
- each key lists, puts, gets and deletes `proof/<timestamp>` in its own bucket;
- each key's list, get, put and delete in the other bucket are denied;
- each key's `put-bucket-versioning` and `put-bucket-acl` are denied;
- with the prod key: overwrite, delete, list versions, copy the first version back (restore), and
  delete by version id (denied);
- settings read back: both `NoPublicAccess`, prod `Enabled`, staging `Disabled`, the rules as in R5.

**Anonymous access**: extend `scope-proof.sh anonymous` to list the two media buckets, run in CI.

**Share links**: the storage identities have no API key, and their policy grants no `PAR_MANAGE`,
so neither can create a share link. The S3 interface has no share-link call. The bootstrap test and
the policy read-back prove this.

**ACL case** (**verify**): Oracle's S3 interface may not implement bucket ACLs. A `NotImplemented`
reply is therefore recorded as "not offered", which is also a pass. Any 2xx reply fails. This is
the one case where `denied` also accepts `NotImplemented`; `put-bucket-versioning` must still be
an authorisation denial.

**Proof leftovers**: the prod proof leaves two tiny previous versions. They expire through the rule
after 30 days. A follow-up check at day 32 confirms they are gone, which proves SC-004's second
half.

## R11. PR order

**Decision**: Two PRs:
1. **bootstrap**: the lifecycle service policy (R6) and the narrowed prod storage rule (R4). Policies
   only: 1 add, 1 in-place change.
2. **prod**: `modules/storage`, `stacks/prod/media.tf`, outputs, tests, runbook, guide.

The lifecycle policy fails without PR 1's apply, so PR 1 must be applied first.

**uat test**: none. No server, image, cloud-init or network change; the servers' secret rules are
untouched.
