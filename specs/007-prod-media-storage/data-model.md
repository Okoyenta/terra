# Data Model: Prod Media Storage

The "entities" are the resources this brief adds or changes. Values are those used in prod.

## Media bucket (`oci_objectstorage_bucket`, `modules/storage`)

| Field | `ai-media-prod` | `ai-media-staging` | Rule |
|---|---|---|---|
| name | `ai-media-prod` | `ai-media-staging` | `^ai-[a-z0-9-]+$`; must equal the bucket in bootstrap's secret (R9) |
| compartment | `ai/prod` | `ai/prod` | both in prod: staging runs on the prod servers |
| namespace | data source | data source | never hard-coded |
| access_type | `NoPublicAccess` | `NoPublicAccess` | fixed in the module; TERRA-OCI-001 |
| storage_tier | `Standard` | `Standard` | fixed |
| auto_tiering | `Disabled` | `Disabled` | fixed (R2) |
| versioning | `Enabled` | `Disabled` | from `versioning` input; required when a cleanup period is set |
| object_events_enabled | `false` | `false` | fixed |
| freeform_tags | `env=prod, stack=prod, role=media, serves=prod, managed_by=terra` | same, `serves=staging` | FR-018 |

**Lifecycle**: created once and never replaced. Deletion is blocked by `allow-destroy`, and OCI
refuses to delete a non-empty bucket. Renaming forces replacement and is treated as a migration.

## Cleanup rule (`oci_objectstorage_object_lifecycle_policy`)

The version rule: in the lifecycle policy of each bucket with `previous_version_days` set, so only `ai-media-prod`.

| Field | Value |
|---|---|
| rule name | `delete-previous-versions` |
| target | `previous-object-versions` |
| action | `DELETE` |
| time | `30` `DAYS`, counted from when a version stops being current |
| is_enabled | `true` |
| object filter | none |

**Validation**: `previous_version_days` must be null, or a whole number from 1 to 365 with
`versioning = true`.

## Unfinished-upload rule (same lifecycle policy)

Every bucket has one lifecycle policy holding this rule (spec FR-010a).

| Field | Value |
|---|---|
| rule name | `abort-unfinished-uploads` |
| target | `multipart-uploads` |
| action | `ABORT` |
| time | `abort_multipart_days` (`7`) `DAYS` |
| is_enabled | `true` |

**Validation**: `abort_multipart_days` is a whole number from 1 to 30.

## Storage alarm (`oci_monitoring_alarm`)

| Field | Value |
|---|---|
| display_name | `prod-media-storage` |
| namespace / metric compartment | `oci_objectstorage` / `ai/prod` |
| query | `StoredBytes[1h].grouping().sum() > 16106127360` |
| severity / pending / repeat | `WARNING` / `PT5M` / `PT24H` |
| destination | `prod-alerts` topic |
| body | names `docs/runbook.md#media-storage` |

**Validation**: `storage_alarm_gb` is a whole number from 1 to 19, so the alarm fires before the
free 20 GB is used.

## Storage identity (existing, bootstrap; changed)

| Identity | Bucket | Rights after this brief | Key delivered as |
|---|---|---|---|
| `app-storage-prod` | `ai-media-prod` | read buckets; manage objects **except** `OBJECT_VERSION_DELETE` | `pons-media-prod-s3` |
| `app-storage-staging` | `ai-media-staging` | read buckets; manage objects (unchanged) | `pons-media-staging-s3` |

Neither has an API key or `PAR_MANAGE`. Each secret holds `access_key_id`, `secret_access_key`,
`endpoint` and `bucket`.

## Lifecycle service policy (new, bootstrap, `modules/storage-service-identity`)

| Field | Value |
|---|---|
| name | `prod-objectstorage-lifecycle-policy` (tenancy) |
| statements | `Allow service objectstorage-<region> to manage objects in compartment ai:prod where target.bucket.name = '<bucket>'`, for `ai-media-prod` and `ai-media-staging` |
| fallback | `… manage object-family in compartment ai:prod` (R6 verify) |

## Object version lifecycle (prod bucket)

```text
written ──overwrite/delete──▶ previous version ──30 days──▶ deleted by the rule
   ▲                                │
   └──────── restore (copy back) ◀──┘   (owner or app key; deleting a version: owner only)
```
