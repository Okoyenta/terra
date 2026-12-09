# Contract: the two PRs, the handover to pons, the runbook and the proof script

## PR 1: bootstrap ("Let Object Storage expire old prod media versions; stop the prod media key deleting them (no spend)")

**Changes**:
- `bootstrap/identities.tf`: in `app-storage-prod`, the object statement becomes
  `Allow group GROUP to manage objects in compartment ai:prod where all {target.bucket.name = 'ai-media-prod', request.permission != 'OBJECT_VERSION_DELETE'}`.
  The `read buckets` statement is unchanged. `app-storage-staging` is unchanged.
- `bootstrap/server-identities.tf`: `module "storage_service_identity"` (env `prod`,
  `compartment_path = "ai:prod"`, `bucket_names = ["ai-media-prod", "ai-media-staging"]`, `region = var.region`),
  with `depends_on = [module.compartment_env]`.
- `bootstrap/tests/invariants.tftest.hcl`: asserts both changes, and that no storage identity
  gains `PAR_MANAGE`, `manage buckets` or an API key.

**Expected plan**: `1 to add, 1 to change, 0 to destroy`. The changed policy is
`app-storage-prod-policy`, updated in place.

**Apply**: `identity-apply`, by the owner (constitution VI with its recorded exception).

**Rollback**: revert and re-apply. If prod is already applied, the lifecycle rule stays in place
but stops running until the policy returns.

## PR 2: prod ("Add private media stores for prod and staging, with 30-day version history on prod (no spend)")

**Changes**:
- `modules/storage` (new, see [storage-module.md](./storage-module.md)).
- `stacks/prod/media.tf`:

  ```hcl
  module "media" {
    source         = "../../modules/storage"
    env            = "prod"
    compartment_id = local.compartment_id
    region         = var.region
    buckets = {
      prod    = { name = "ai-media-prod",    serves = "prod",    versioning = true,  previous_version_days = 30 }
      staging = { name = "ai-media-staging", serves = "staging", versioning = false }
    }
    alarm_topic_id   = module.alerts.topic_id
    storage_alarm_gb = 15
    tags             = local.tags
  }
  ```

- `stacks/prod/outputs.tf`: `media_buckets`, `media_s3_endpoint`, `object_storage_namespace`.
- `stacks/prod/tests/prod.tftest.hcl`:
  - the names equal `ai-media-prod` and `ai-media-staging`, the bucket names in bootstrap's
    `storage_secrets`;
  - prod has versioning and the 30-day rule; staging has neither;
  - no output is sensitive or holds a key.
- `scripts/media-proof.sh` (new) and `scripts/scope-proof.sh` (anonymous case gains the media
  buckets).
- `docs/runbook.md`, the build guide and `CLAUDE.md`.

**Expected plan**: `5 to add, 0 to change, 0 to destroy`: 2 buckets, 2 lifecycle policies, 1 alarm.
The `allow-destroy` guard reports nothing destroyed.

**Prerequisite**: PR 1 applied (research R6); otherwise the lifecycle policy fails with an
authorisation error.

**Rollback**: while the buckets are empty, revert with `allow-destroy`. After data exists, agree a
migration first (constitution VI).

## Handover to pons (linked pons work)

| What | Where | pons uses it for |
|---|---|---|
| `media_buckets` | prod output | bucket per Compose project (prod or staging) |
| `media_s3_endpoint`, region | prod output, also inside each secret | S3 client config: path-style addressing, signing region = region id |
| `pons-media-prod-s3`, `pons-media-staging-s3` | prod vault (spec 001) | access key per app environment; prod key only in prod's Compose project |

A pons change is linked for the app environment configuration. Media backups to R2 are a separate
pons decision.

## Runbook entries (`docs/runbook.md`)

- **`media-storage`**:
  - Alarm `prod-media-storage`, WARNING, `prod-alerts`.
  - Means: the media stores hold more than 15 GiB.
  - Do: find the largest prefixes and versions; clean up; remove old versions early if needed
    (owner credential); otherwise record an ADR to pay before 20 GB.
- **`media-restore`**: list a file's versions, then copy the chosen version back as current. Works
  for 30 days. The owner's CLI or pons can do it.
- **`media-key-rotate`**: rotate the storage identity's customer secret key through a bootstrap
  re-apply, as in the root README's "Rotating keys". The vault secret gets a new version, pons
  re-reads it, and the old key is revoked. No code change; no person sees the key.

## `scripts/media-proof.sh`

**Usage**: `PONS_PROFILE=<pons> OCI_CLI_PROFILE=<owner> scripts/media-proof.sh`

**Needs**: `PROOF_PROD_VAULT`, `PROOF_PROD`, `PROOF_REGION`, `PROOF_NAMESPACE`; the `aws` CLI v2
and `jq`.

**Rules**:
- Keys are read with the pons profile into variables. They are exported only to each `aws`
  invocation, never echoed, never written, and unset on exit (`trap`).
- Denied means an `AccessDenied`/`403`/`404` from the server, never any other error, the same rule
  as `scope-proof.sh`.
- Output is a markdown table of the cases in research R10. The exit code is non-zero if any case
  fails.
- Test objects are written under `proof/` and deleted. The two prod versions left behind expire
  through the rule.
