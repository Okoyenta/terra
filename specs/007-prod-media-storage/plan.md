# Implementation Plan: Prod Media Storage — private S3-compatible file stores for prod and staging

**Branch**: `007-prod-media-storage` | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/007-prod-media-storage/spec.md`

## Summary

The new module **`modules/storage`** creates, from a `buckets` map:

- private, Standard-tier buckets with auto-tiering off;
- a lifecycle policy for every bucket: unfinished uploads abandoned after 7 days, plus the version
  rule where a cleanup period is set;
- one storage alarm summing the compartment's `StoredBytes`.

`stacks/prod/media.tf` calls it with two buckets:

- `ai-media-prod`: versioning on, previous versions deleted after 30 days;
- `ai-media-staging`: versioning off, only the unfinished-upload rule.

The alarm is WARNING at 15 GiB, on `prod-alerts`, with runbook `media-storage`.

The identities, keys and vault secrets already exist (spec 001), so bootstrap changes only twice:

- a service policy lets Object Storage carry out the lifecycle rules on the two media buckets
  (research R6);
- the prod storage key loses `OBJECT_VERSION_DELETE` (research R4), so the 30-day history survives
  a leaked key.

There are two PRs, bootstrap then prod. The proofs run from the owner's laptop, with keys read from
the vault into the script's environment only (research R10). Cost: 0 USD.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; Bash for the proof
script.

**Primary Dependencies**: `oracle/oci ~> 9.15`. It provides `oci_objectstorage_bucket`,
`oci_objectstorage_object_lifecycle_policy`, `oci_monitoring_alarm`, `oci_identity_policy` and
`data.oci_objectstorage_namespace`. The provider is already pinned, so there is no lock-file change.
The proof needs the `aws` CLI v2 and `jq` on the owner's laptop.

**Storage**: `oci` backend, key `stacks/prod/terraform.tfstate`, plus bootstrap's own store. The new
data stores are the two buckets in `ai/prod`.

**Testing**:
- `terraform test`, plan only, with mocks:
  - new `modules/storage/tests/storage.tftest.hcl`;
  - additions to `stacks/prod/tests/prod.tftest.hcl`;
  - `bootstrap/tests/invariants.tftest.hcl` and the new module's tests.
- The existing trivy check TERRA-OCI-001 (`no_public_bucket`) covers public access.
- Real proofs go in `docs/proofs/0007-prod-media-storage.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: OCI home region (eu-frankfurt-1), compartment `ai/prod`; GitHub-hosted runners;
the owner's laptop for the key proofs.

**Project Type**: Infrastructure-as-code repository: two new modules, two roots changed, one proof
script.

**Performance Goals**:
- Apply in minutes; buckets are created at once.
- The alarm notifies within about 1 hour of storage passing 15 GiB, because the metric is hourly.
- Expired versions are removed within a few days of turning 30 days old.

**Constraints**:
- 0 USD; no public bucket.
- No key in plans, outputs, logs or on disk.
- No `-target`, no `terraform state`, no hard-coded OCIDs.
- Bucket names must match bootstrap's secrets.

**Scale/Scope**:
- prod: +2 buckets, +2 lifecycle policies, +1 alarm, +3 outputs.
- bootstrap: +1 policy, 1 policy changed in place.
- 3 runbook entries and 1 proof script.
- 2 PRs.

There are no open NEEDS CLARIFICATION items. Provider details to confirm at the first plan or apply
are marked **verify** in research.md (R3, R4, R6, R7), each with a fallback.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS.*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Buckets, the rule, the alarm and both policies are in code. A same-named bucket found at apply is adopted with `import`. The weekly drift check covers prod. |
| 2 | Free, cost stated (II) | PASS | Standard tier, auto-tiering off, no replication, Oracle-managed keys. 20 GB and 50,000 requests a month are free; the 15 GiB alarm and the 1 USD budget alert guard both (R7, R8). **0 USD**. |
| 3 | Zero public exposure (III) | PASS | `NoPublicAccess` on both buckets, enforced by TERRA-OCI-001 and tests. No share links: the identities lack an API key and `PAR_MANAGE`. Servers reach Object Storage through the existing service gateway. |
| 4 | Isolation (IV) | PASS | Separate buckets for prod and staging. Each key is confined by bucket name, proved both ways. No new network path. Nothing reads prod's state. |
| 5 | Modular (V) | PASS | `modules/storage` (buckets, rules, alarm) and `modules/storage-service-identity` (one policy) each do one job and configure no provider. Inputs are typed, described and validated (names, days, threshold). terraform-docs READMEs. |
| 6 | Change safety (VI) | PASS | Versioning on for the prod media bucket, as the constitution requires. Deleting a bucket is blocked by `allow-destroy`, and OCI refuses to delete a non-empty bucket. Rollback for PR 2 is a revert with `allow-destroy` while the buckets are empty; after that, data migration is agreed first. Rollback for PR 1 is a revert, re-applied. No server-level change, so no uat run is needed. |
| 7 | Secrets, least privilege (VII) | PASS | No new credential. The prod key is **narrowed**: it can no longer delete versions. The service principal is scoped to the two media buckets. Keys are never output or printed; the proof script holds them in memory only. |
| 8 | Boundaries (VIII) | PASS | terra rents the buckets. App configuration, signed links and backups of media are pons and fabrica work. Handover is by outputs and the existing vault secrets. |
| 9 | Portability (IX) | PASS | Apps use the S3 API only. Lifecycle and versioning are store settings, invisible to app code. No vendor-only feature is exposed to apps. |
| 10 | Observable (X) | PASS | Each new bucket is watched by a storage alarm in the same change: `prod-media-storage` sums every bucket in the prod compartment. One alarm is used instead of one per bucket, because the limit it protects (the free 20 GiB) is shared. A per-bucket alarm would need thresholds that add up to that limit, and would split one decision across two emails. WARNING, `prod-alerts`, runbook `media-storage`; `media-restore` and `media-key-rotate` also added. Tags `env`, `role = media`, `stack`, `managed_by`, plus `serves`. |
| 11 | Simplicity (XI) | PASS | Two buckets, their cleanup rules, one alarm. Cloudflare cache and request alarm are deferred until there is a measured need. The problem solved is giving app files a shared, private, portable home off server disks. |

**Guide deviations, following the spec and constitution**:
- The storage user and key come from bootstrap, one per environment, and reach pons through the
  vault, where the guide had the `storage` module and a sensitive output.
- The `media.appliedintelligent.com` cache is out of scope.
- The prod key cannot delete versions.

The guide is updated in PR 2.

## Project Structure

### Documentation (this feature)

```text
specs/007-prod-media-storage/
├── spec.md
├── plan.md                         # this file
├── research.md                     # R1–R11
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── storage-module.md           # module inputs, outputs, guarantees
│   └── prod-and-bootstrap.md       # PR 1, PR 2, handover, runbook, proof script
├── checklists/requirements.md
└── tasks.md                        # /speckit-tasks
```

### Source Code (repository root)

```text
bootstrap/                          # PR 1
├── identities.tf                   # app-storage-prod: manage objects … request.permission != 'OBJECT_VERSION_DELETE'
├── server-identities.tf            # module "storage_service_identity" (prod)
└── tests/invariants.tftest.hcl     # asserts both
modules/storage-service-identity/   # PR 1, new: one oci_identity_policy
├── main.tf  variables.tf  outputs.tf  versions.tf  README.md
└── tests/storage-service-identity.tftest.hcl

modules/storage/                    # PR 2, new
├── main.tf                         # namespace, buckets, lifecycle policies
├── alarm.tf                        # StoredBytes alarm
├── variables.tf  outputs.tf  versions.tf  README.md
└── tests/storage.tftest.hcl
stacks/prod/                        # PR 2
├── media.tf (new)  outputs.tf  README.md
└── tests/prod.tftest.hcl
scripts/media-proof.sh              # PR 2, owner-run proof (research R10)
scripts/scope-proof.sh              # PR 2, anonymous case lists the media buckets
docs/runbook.md                     # media-storage, media-restore, media-key-rotate
docs/proofs/0007-prod-media-storage.md   # owner, after the applies
terra Infrastructure Repository Build Guide.md, CLAUDE.md
```

**Structure Decision**: two PRs, one root each, in the order bootstrap → prod (research R11). The new
identity module ships with bootstrap, the root that uses it.

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| Narrowing `app-storage-prod` (a bootstrap change the description did not name) | Without it, a leaked prod key could delete the 30-day history the spec relies on for recovery (R4) | Leaving it leaves the history useless against the most likely loss. A retention rule cannot coexist with versioning. |
| The alarm counts the prod compartment, not the whole tenancy (spec FR-016 amended) | A tenancy-wide metric read would widen the everyday credential's rights into `terraform` | The state stores already alarm at 1 GiB each; the 5 GiB margin covers them (R7). |
| Key proofs run from the owner's laptop, not CI | No CI identity may read the pons secrets; spec 001 proves pons the same way | Giving a CI identity those reads would widen it permanently, only for a one-off proof. |
