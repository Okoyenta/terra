# Contract: `modules/storage`

This module creates private object storage buckets for app files, their cleanup rules, and one
storage alarm for the compartment. It configures no provider and creates no identity or key.
Identities and keys are bootstrap's (spec 001).

## Inputs

| Name | Type | Default | Validation |
|---|---|---|---|
| `env` | `string` | (none) | one of `prod`, `uat`, `dev`; used in the alarm name `<env>-media-storage` |
| `compartment_id` | `string` | (none) | starts with `ocid1.compartment.` |
| `region` | `string` | (none) | looks like `eu-frankfurt-1`; used for the S3 endpoint |
| `buckets` | `map(object({ name = string, serves = string, versioning = bool, previous_version_days = optional(number) }))` | (none) | at least one bucket; names match `^ai-[a-z0-9-]+$` and are unique; `serves` is `prod` or `staging`; `previous_version_days` is null or a whole number from 1 to 365, and only when `versioning = true` |
| `abort_multipart_days` | `number` | `7` | whole number from 1 to 30 |
| `alarm_topic_id` | `string` | (none) | starts with `ocid1.onstopic.` |
| `storage_alarm_gb` | `number` | `15` | whole number from 1 to 19 |
| `tags` | `map(string)` | `{}` | (none) |

There is deliberately no input for access type, tier, auto-tiering, events or encryption key: they
are fixed (spec FR-002, FR-003).

## Outputs

| Name | Value |
|---|---|
| `bucket_names` | map from key to bucket name, e.g. `{ prod = "ai-media-prod", staging = "ai-media-staging" }` |
| `namespace` | the tenancy's Object Storage namespace |
| `s3_endpoint` | `https://<namespace>.compat.objectstorage.<region>.oraclecloud.com` |
| `alarm_id` | the storage alarm's id |
| `settings` | per bucket: name, access type, versioning and its lifecycle rules as `"<target> <action> <days> DAYS"`; plus the alarm query and destinations. Read by the stack tests (a stack test cannot read a module's resources) |

No output carries a key or any secret.

## Guarantees (asserted by `tests/storage.tftest.hcl`, plan only, mocked)

1. Every bucket has `access_type = "NoPublicAccess"`, `storage_tier = "Standard"`,
   `auto_tiering = "Disabled"` and `object_events_enabled = false`.
2. `versioning` is `"Enabled"` when the input is true and `"Disabled"` otherwise.
3. Every bucket has one lifecycle policy. It always holds the enabled rule
   `abort-unfinished-uploads` (`multipart-uploads`, `ABORT`, `abort_multipart_days` in `DAYS`).
   Buckets with `previous_version_days` also hold `delete-previous-versions`
   (`previous-object-versions`, `DELETE`, the given days in `DAYS`, no filter); others hold no
   other rule.
4. Each input validation refuses its bad case:
   - days without versioning;
   - days of 0 or more than 365;
   - `abort_multipart_days` of 0 or more than 30;
   - a bad name;
   - an alarm threshold of 20 or more.
5. One alarm: namespace `oci_objectstorage`, the compartment as the metric compartment, the
   threshold `storage_alarm_gb × 1024³` in the query, `WARNING`, the given topic, and a body that
   names `docs/runbook.md#media-storage`.
6. Tags: every bucket and the alarm carry the input tags plus `role = "media"` and
   `managed_by = "terra"`. Each bucket also carries `serves`.

# Contract: `modules/storage-service-identity`

| Input | Type | Validation |
|---|---|---|
| `env` | `string` | `prod`, `uat` or `dev` |
| `tenancy_ocid` | `string` | starts with `ocid1.tenancy.` |
| `region` | `string` | region id format |
| `compartment_path` | `string` | for example `ai:prod` |
| `tags` | `map(string)` | (none) |

The module creates one `oci_identity_policy` in the tenancy, named
`<env>-objectstorage-lifecycle-policy`, with one statement:
`Allow service objectstorage-<region> to manage object-family in compartment <path>`. (The first
version had one bucket-scoped statement per bucket; OCI refused it, research R6 outcome, #49.)

Outputs: `policy_id`, `policy_statements`. Tests assert the exact statement, that it stays in the
compartment, and that no tenancy-wide or `all-resources` right appears.
