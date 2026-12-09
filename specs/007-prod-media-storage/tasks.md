---

description: "Task list for prod media storage: private S3-compatible stores for prod and staging"
---

# Tasks: Prod Media Storage — private S3-compatible file stores for prod and staging

**Input**: Design documents from `specs/007-prod-media-storage/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 7, FR-019). Test tasks come first in
each story and must fail before their implementation exists. All are `terraform test` runs, plan
only, with mocks. Public access is also guarded by the existing trivy check TERRA-OCI-001.

**Organization**: grouped by user story. **Delivery is two PRs in a fixed order** (research R11):

- **PR 1, bootstrap**: Phase 2. Merged and applied first; the prod lifecycle policy fails without it.
- **PR 2, prod**: Phases 1 and 3–10. Merged only after PR 1 is applied.

**Agent rule**: tasks marked **(owner)** are done only by the owner. They are:
- applies, with the reviewed counts;
- CLI reads with real credentials;
- running `scripts/media-proof.sh`;
- recording proofs.

Agents run `plan`, tests and checks. They never apply, and never read `*.tfvars`, state, keys or
secret contents (CLAUDE.md; constitution Agent Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US7 from spec.md
- Paths are relative to the repository root

---

## Phase 1: Setup (Shared Infrastructure, PR 2)

**Purpose**: an empty `modules/storage` that `init` and `validate` accept.

- [X] T001 Create `modules/storage/` with the following files:
  - `versions.tf`: `oracle/oci ~> 9.15`, `required_version = "~> 1.15.0"`, no provider block, as in `modules/mysql/versions.tf`;
  - empty `main.tf`, `alarm.tf`, `variables.tf` and `outputs.tf`.

  The header comment in `main.tf` names spec 007, constitution III, IV and VI, and says identities and keys are bootstrap's.
- [X] T002 [P] Create `modules/storage/tests/storage.tftest.hcl` with `mock_provider "oci"`.
  - Override `data.oci_objectstorage_namespace` with a fixed fake namespace.
  - Add a `variables {}` block of valid inputs per contracts/storage-module.md Inputs: the prod and staging buckets exactly as in contracts/prod-and-bootstrap.md PR 2, `region = "eu-frankfurt-1"`, and fake OCIDs with the right prefixes.

**Checkpoint**: `terraform -chdir=modules/storage init -backend=false && terraform -chdir=modules/storage validate` passes.

---

## Phase 2: Foundational — PR 1, bootstrap (blocks the prod apply)

**Purpose**:
- Object Storage may carry out the cleanup rules on the two media buckets in `ai:prod` (research R6).
- The prod key loses `OBJECT_VERSION_DELETE` (research R4, spec FR-007a).

This is its own PR, applied before PR 2 (contracts/prod-and-bootstrap.md PR 1).

- [X] T003 [P] Create `modules/storage-service-identity/` (`versions.tf`, `main.tf`, `variables.tf`, `outputs.tf`) per contracts/storage-module.md "Contract: modules/storage-service-identity", mirroring `modules/mysql-identity`.
  - It creates one `oci_identity_policy` in the tenancy, named `<env>-objectstorage-lifecycle-policy`, with one bucket-scoped statement per bucket (data-model.md Lifecycle service policy.statement).
  - Every variable is typed, described and validated.
  - The output is `policy_id`.
  - A header comment cites spec 007 research R6 and the fallback.
- [X] T004 [P] Write `modules/storage-service-identity/tests/storage-service-identity.tftest.hcl` (mocked). Assert:
  - the policy name;
  - one statement per bucket, each starting `Allow service objectstorage-eu-frankfurt-1 to manage objects in compartment ai:prod where target.bucket.name = '`;
  - no statement contains `object-family`, `buckets` or `tenancy`;
  - validation failures for an empty `bucket_names` and a bad region.
- [X] T005 Write failing tests in `bootstrap/tests/invariants.tftest.hcl`:
  - (a) the `app-storage-prod` object statement contains `request.permission != 'OBJECT_VERSION_DELETE'` and `target.bucket.name = 'ai-media-prod'` (data-model.md Storage identity, `app-storage-prod` rights);
  - (b) the `app-storage-staging` statements are unchanged;
  - (c) no `app-storage-*` statement contains `PAR_MANAGE`, `manage buckets` or `object-family`, and neither identity has an API key (spec FR-007);
  - (d) `module.storage_service_identity` exists for `prod` with `bucket_names = ["ai-media-prod", "ai-media-staging"]`.
- [X] T006 In `bootstrap/identities.tf`, change the `app-storage-prod` object statement to `Allow group GROUP to manage objects in compartment ai:prod where all {target.bucket.name = 'ai-media-prod', request.permission != 'OBJECT_VERSION_DELETE'}`.
  - Add a comment citing spec 007 FR-007a and research R4, with its fallback (the explicit permission list).
  - Leave the `read buckets` statement and `app-storage-staging` untouched.
- [X] T007 In `bootstrap/server-identities.tf`, add `module "storage_service_identity"` per contracts/prod-and-bootstrap.md PR 1:
  - `env = "prod"`, `tenancy_ocid`, `region = var.region`, `compartment_path = "ai:prod"`, `bucket_names = ["ai-media-prod", "ai-media-staging"]`, and the tags merged with `env = "prod"`;
  - `depends_on = [module.compartment_env]`;
  - a comment explaining why it exists.
- [X] T008 Generate `modules/storage-service-identity/README.md` with terraform-docs and regenerate `bootstrap/README.md`. Run `scripts/run-tests.sh` and `pre-commit run --all-files`; T004 and T005 now pass.
- [X] T009 Open PR 1, titled "Let Object Storage expire old prod media versions; stop the prod media key deleting them (no spend)".
  - Check the bootstrap plan counts: `1 to add, 1 to change, 0 to destroy`. The change is `app-storage-prod-policy`, in place.
  - The PR body states: the reason for each change, rollback by revert, no uat test (no server-level change), and cost 0 USD.
- [X] T010 (owner) Merge PR 1 and run the bootstrap apply with the reviewed counts. If OCI refuses `!=` on `request.permission`, apply research R4's fallback in a follow-up PR and note it in research.md.

**Checkpoint**: PR 1 applied. The lifecycle service policy exists, and the prod key no longer has `OBJECT_VERSION_DELETE`.

---

## Phase 3: User Story 1 — The apps get private prod and staging stores behind a standard interface (P1) 🎯 MVP

**Goal**: two buckets in `ai/prod`, with the names and endpoint handed to pons as outputs.

**Independent Test**: The prod plan adds exactly the buckets, rule and alarm. The outputs give both
names and the endpoint, and no key.

### Tests for User Story 1

- [X] T011 [P] [US1] In `modules/storage/tests/storage.tftest.hcl`, add run `buckets`. Assert:
  - two buckets with the input names, in `var.compartment_id`, in the mocked namespace (data-model.md Media bucket.name, Media bucket.compartment, Media bucket.namespace);
  - `storage_tier == "Standard"`, `auto_tiering == "Disabled"` and `object_events_enabled == false` (data-model.md Media bucket.storage_tier, Media bucket.auto_tiering, Media bucket.object_events_enabled);
  - `output.bucket_names == { prod = "ai-media-prod", staging = "ai-media-staging" }`;
  - `output.s3_endpoint == "https://<fake-ns>.compat.objectstorage.eu-frankfurt-1.oraclecloud.com"`.
- [X] T012 [P] [US1] In `modules/storage/tests/storage.tftest.hcl`, add validation runs with `expect_failures` for:
  - a bucket name not matching `^ai-[a-z0-9-]+$`;
  - duplicate names;
  - `serves` not in `prod`/`staging`;
  - an empty `buckets` map;
  - a bad region (contracts/storage-module.md Inputs, `region`).

  The first two cases cite data-model.md Media bucket.name.
- [X] T013 [P] [US1] In `stacks/prod/tests/prod.tftest.hcl`, add run `media`. Assert:
  - `module.media` buckets are named exactly `ai-media-prod` and `ai-media-staging`, the bucket names in bootstrap's `storage_secrets` (research R9), with a comment naming `bootstrap/identities.tf` as the other half;
  - outputs `media_buckets`, `media_s3_endpoint` and `object_storage_namespace` exist and are not sensitive.

### Implementation for User Story 1

- [X] T014 [US1] In `modules/storage/variables.tf`, add `env`, `compartment_id`, `region`, `buckets` (the optional `previous_version_days` included), `alarm_topic_id`, `storage_alarm_gb` and `tags`, with types, descriptions and validations exactly as contracts/storage-module.md Inputs. The cross-field rule for days is enforced in T028.
- [X] T015 [US1] In `modules/storage/main.tf`, add:
  - `data "oci_objectstorage_namespace"`;
  - `oci_objectstorage_bucket.this` with `for_each = var.buckets` and the fixed settings of data-model.md Media bucket (`.access_type`, `.storage_tier`, `.auto_tiering`, `.object_events_enabled`), with no `kms_key_id`;
  - `versioning = each.value.versioning ? "Enabled" : "Disabled"` (data-model.md Media bucket.versioning; research R3);
  - `freeform_tags` per data-model.md Media bucket.freeform_tags.
- [X] T016 [US1] In `modules/storage/outputs.tf`, add `bucket_names`, `namespace`, `s3_endpoint` and `alarm_id` (the alarm arrives in T035; until then, leave `alarm_id` out), per contracts/storage-module.md Outputs.
- [X] T017 [US1] Create `stacks/prod/media.tf` with `module "media"` exactly as contracts/prod-and-bootstrap.md PR 2. Add a header comment covering:
  - spec 007;
  - the keys being bootstrap's (`pons-media-*-s3`);
  - the dependency on PR 1's lifecycle policy.
- [X] T018 [US1] In `stacks/prod/outputs.tf`, add `media_buckets`, `media_s3_endpoint` and `object_storage_namespace`, with descriptions saying pons reads keys from the vault, never from outputs (research R9).
- [X] T019 [US1] Run `scripts/run-tests.sh`; T011–T013 pass. Run `terraform -chdir=stacks/prod validate`.

**Checkpoint**: the stores exist in a plan with the right names and outputs.

---

## Phase 4: User Story 2 — Staging can never touch prod files (P1)

**Goal**: each key works only on its own store; neither changes settings or shares links. Rights
come from bootstrap (Phase 2 tests); this phase builds the real proof.

**Independent Test**: `scripts/media-proof.sh` shows every cross-store attempt denied and every
same-store attempt allowed.

- [X] T020 [US2] Create `scripts/media-proof.sh` per contracts/prod-and-bootstrap.md `scripts/media-proof.sh` and research R10. Pattern: `scripts/scope-proof.sh`, with `record`, `denied` and `allowed`, a markdown table, and a non-zero exit on failure.
  - Read both secrets with `oci --profile "$PONS_PROFILE" secrets secret-bundle get-secret-bundle-by-name`, decode them with `jq` into variables, and never echo them. `trap` unsets them on exit.
  - Run `aws s3api --endpoint-url "$endpoint" --region "$PROOF_REGION"` with path-style addressing, passing the keys only as per-command environment variables.
  - Own-store cases: list, put `proof/<ts>-<key>.txt`, get, delete: allowed.
  - Cross-store cases, both directions: list, get, put and delete are denied.
  - Settings cases: `put-bucket-versioning` is denied; `put-bucket-acl` is denied or `NotImplemented` (research R10 ACL case).
- [X] T021 [US2] Add `scripts/tests/media-proof.test.sh`, in the style of `scripts/tests/capacity-retry.test.sh`. It stubs `oci` and `aws` on `PATH` and checks:
  - an `AccessDenied` reply counts as denied;
  - any other error fails;
  - a 2xx reply on a cross-store case fails;
  - no secret value from the stubbed secret appears in the output.

  Wire it into `scripts/run-tests.sh` if the other `scripts/tests/*.test.sh` are wired there.

**Checkpoint**: the proof script passes its stub test and is ready for the owner.

---

## Phase 5: User Story 3 — Nobody on the internet can read the stores (P1)

**Goal**: both buckets private; anonymous access refused.

**Independent Test**: tests and trivy assert `NoPublicAccess`; anonymous listing is denied in CI.

- [X] T022 [P] [US3] In `modules/storage/tests/storage.tftest.hcl`, extend run `buckets`: every bucket has `access_type == "NoPublicAccess"` (data-model.md Media bucket.access_type).
- [ ] T023 [US3] Run `trivy config modules/storage` and confirm TERRA-OCI-001 evaluates `oci_objectstorage_bucket.this`. On a scratch copy, set `access_type = "ObjectRead"` and confirm it is reported, then discard the copy. If the `for_each` bucket is not seen, extend `.trivy/checks/no_public_bucket.rego` and add a fixture under `.trivy/fixtures/`.
- [X] T024 [US3] In `scripts/scope-proof.sh`, case `anonymous`: add `ai-media-prod` and `ai-media-staging` to the list of buckets that must be refused, and update the usage comment and the comment on the step in `.github/workflows/scope-proof.yml`.

- [X] T024a [P] [US5] In `scripts/scope-proof.sh`, add `denied "read pons-media-prod-s3"` and `denied "read pons-media-staging-s3"` (`get-secret-bundle-by-name` against `$PROOF_PROD_VAULT`) to the `uat` and `dev-operator` cases. Comment that servers are covered by spec 006's `server-*` narrowing (`docs/proofs/0006-prod-mysql.md`), and that terra's own CI credentials can read prod secrets and are not counted (spec 006 FR-015).

**Checkpoint**: privacy is guarded in code, in trivy and in the CI proof.

---

## Phase 6: User Story 4 — Prod mistakes are recoverable for 30 days, then cleaned up (P1)

**Goal**: prod history on, with one 30-day rule; staging has neither. The prod key cannot delete
versions (Phase 2).

**Independent Test**: tests assert versioning and the rule. The proof shows overwrite, delete and
restore working, and version delete refused.

### Tests for User Story 4

- [X] T025 [P] [US4] In `modules/storage/tests/storage.tftest.hcl`, add run `history`. Assert:
  - the prod bucket has `versioning == "Enabled"` and the staging bucket `"Disabled"` (data-model.md Media bucket.versioning);
  - one `oci_objectstorage_object_lifecycle_policy` per bucket, keyed `prod` and `staging`;
  - `prod` holds two rules: `delete-previous-versions` with `target == "previous-object-versions"`, `action == "DELETE"`, `time_amount == 30`, `time_unit == "DAYS"`, `is_enabled == true` and no `object_name_filter` (data-model.md Cleanup rule); and `abort-unfinished-uploads` as below;
  - `staging` holds only `abort-unfinished-uploads`: `target == "multipart-uploads"`, `action == "ABORT"`, `time_amount == 7`, `time_unit == "DAYS"`, `is_enabled == true` (data-model.md Unfinished-upload rule).
- [X] T026 [P] [US4] In `modules/storage/tests/storage.tftest.hcl`, add validation runs with `expect_failures` (data-model.md Cleanup rule validation):
  - `previous_version_days` set with `versioning = false`;
  - `previous_version_days = 0`;
  - `366`;
  - `1.5`;
  - `abort_multipart_days = 0` and `31` (data-model.md Unfinished-upload rule validation).
- [X] T027 [P] [US4] In `stacks/prod/tests/prod.tftest.hcl`, extend run `media`: prod versioning on, the prod version rule at 30 days, staging with only the unfinished-upload rule, and both with it at 7 days (spec FR-008–FR-010a).

### Implementation for User Story 4

- [X] T028 [US4] In `modules/storage/variables.tf`, add the validation on `buckets`: `previous_version_days` is null, or a whole number from 1 to 365 with `versioning = true` (data-model.md Cleanup rule validation). Add `abort_multipart_days` per contracts/storage-module.md Inputs (data-model.md Unfinished-upload rule validation).
- [X] T029 [US4] In `modules/storage/main.tf`, add `oci_objectstorage_object_lifecycle_policy.this` with `for_each = var.buckets`. Each policy holds:
  - a static `rules` block per data-model.md Unfinished-upload rule (`.target`, `.action`, `.time`, `.is_enabled`), with `time_amount = var.abort_multipart_days`;
  - a `dynamic "rules"` block, present only when `each.value.previous_version_days != null`, per data-model.md Cleanup rule (`.target`, `.action`, `.time`, `.is_enabled`), with `time_amount = each.value.previous_version_days`.

  Both use `bucket` from `oci_objectstorage_bucket.this[each.key].name`, and the namespace. Add a comment on Oracle's counting, on why unfinished uploads need a rule (`StoredBytes` excludes them; research R5), and on PR 1's service policy (research R6).
- [X] T030 [US4] Extend `scripts/media-proof.sh` with the prod history cases (research R10):
  - put v1, then put v2 on the same key;
  - delete it;
  - `list-object-versions` shows both earlier versions;
  - restore v1 with `copy-object --copy-source "<bucket>/<key>?versionId=<v1>"`, then check get returns v1's content;
  - `delete-object --version-id <v1>` is denied (spec FR-007a).

  Delete the restored current object at the end, and print a note that the leftover versions expire by day 30.
- [X] T031 [US4] Run `scripts/run-tests.sh`; T025–T027 pass.

**Checkpoint**: history and cleanup are guarded by tests; the proof covers restore and version delete.

---

## Phase 7: User Story 5 — Keys reach pons through the prod vault, never by hand (P1)

**Goal**: keys only in `pons-media-prod-s3` and `pons-media-staging-s3`; never output, printed or
typed; rotation documented.

**Independent Test**: no output is sensitive or carries a key. The proof confirms both secrets name
their own buckets. The runbook has the rotation steps.

- [X] T032 [P] [US5] In `stacks/prod/tests/prod.tftest.hcl`, extend run `media`: no `media_*` output and no `object_storage_namespace` output contains `secret`, `access_key` or `key_id` in its value, and the storage module declares no sensitive output (spec FR-014).
- [X] T033 [US5] Check that the root `README.md` "Rotating keys" table has a row for the `app-storage-prod` and `app-storage-staging` customer secret keys. Add or correct the row so it says:
  - how to rotate: replace the key through a bootstrap apply, the vault secret gets a new version, pons re-reads it, and the old key is revoked;
  - yearly, and at once on exposure.

  Extend `scripts/media-proof.sh` to confirm that each decoded secret's `bucket` field names its own bucket and `endpoint` equals the prod output. It prints only the field names and pass/fail, never the values.

**Checkpoint**: delivery and rotation are documented and checked without exposing a key.

---

## Phase 8: User Story 6 — The owner is warned before the free storage runs out (P2)

**Goal**: one WARNING alarm at 15 GiB over the prod compartment, on `prod-alerts`.

**Independent Test**: tests assert the query, threshold, severity, topic and runbook name.

- [X] T034 [P] [US6] In `modules/storage/tests/storage.tftest.hcl`, add run `alarm`. Assert, per data-model.md Storage alarm:
  - `display_name == "prod-media-storage"`;
  - `namespace == "oci_objectstorage"`;
  - `metric_compartment_id == var.compartment_id`;
  - `query == "StoredBytes[1h].grouping().sum() > 16106127360"`;
  - `severity == "WARNING"`, `pending_duration == "PT5M"`, `repeat_notification_duration == "PT24H"`;
  - `destinations == [var.alarm_topic_id]`;
  - `body` contains `docs/runbook.md#media-storage`.

  Add `expect_failures` runs for `storage_alarm_gb = 20` and `0`.
- [X] T035 [US6] Create `oci_monitoring_alarm.storage` in `modules/storage/alarm.tf` per data-model.md Storage alarm. The threshold is `var.storage_alarm_gb * 1024 * 1024 * 1024`, formatted as an integer. A header comment cites research R7, with its verify step and fallback (`groupBy(resourceID).max()`). Then add the `alarm_id` output in `modules/storage/outputs.tf`.
- [X] T036 [US6] Add `## media-storage` to `docs/runbook.md`, after `## mysql-unreachable`, per contracts/prod-and-bootstrap.md Runbook entries:
  - alarm, severity and topic;
  - what it means (both stores over 15 GiB; kept versions count);
  - what to do: `oci os bucket get --fields approximateSize` per bucket, `list-object-versions` to find large old versions, removing versions early with an owner credential, or an ADR to pay before 20 GB;
  - the R7 fallback note, if it is used.

**Checkpoint**: the alarm ships in the same change, with its runbook entry (constitution X).

---

## Phase 9: User Story 7 — Tests prove the guards without touching the cloud (P1)

**Goal**: every guard in FR-019 is covered, and each removal breaks a test (SC-008).

**Independent Test**: `scripts/run-tests.sh` passes; each guard removed on a scratch branch fails a test.

- [X] T037 [US7] In `modules/storage/tests/storage.tftest.hcl`, add run `tags`. Assert:
  - every bucket and the alarm carry the input `env` and `stack`, plus `role == "media"` and `managed_by == "terra"`;
  - each bucket's `serves` equals its input (data-model.md Media bucket.freeform_tags).
- [ ] T038 [US7] Generate `modules/storage/README.md` and regenerate `stacks/prod/README.md` with terraform-docs. Run `scripts/run-tests.sh` and `pre-commit run --all-files`; all pass, with no new high or critical trivy findings.
- [X] T039 [US7] SC-008 sweep (local only, not committed). Remove or change each guard one at a time, confirm a failing test or trivy deny each time, then restore:
  - `NoPublicAccess`;
  - prod versioning;
  - the rule's days;
  - the rule's target;
  - the unfinished-upload rule removed from either bucket;
  - a version rule added to staging;
  - the alarm threshold;
  - a tag;
  - the `OBJECT_VERSION_DELETE` exclusion in bootstrap.

  List the results in the PR body.

---

## Phase 10: Polish, PR 2 and owner steps

- [X] T040 [P] Add `## media-restore` and `## media-key-rotate` to `docs/runbook.md`, after `## media-storage`, per contracts/prod-and-bootstrap.md Runbook entries.
  - `media-restore`: `oci os object list-object-versions -bn ai-media-prod --prefix <key>`, then `oci os object copy` from the chosen `--source-version-id` to the same name. It works for 30 days. The app key can also restore by S3 copy.
  - `media-key-rotate`: points to the README rotation row (T033) and `key-exposure`.
- [X] T041 [P] Update `terra Infrastructure Repository Build Guide.md`:
  - "App files" section: keys from bootstrap, one per environment, delivered through the prod vault (not a sensitive output); the prod key cannot delete versions; 30-day version history; the `media.appliedintelligent.com` cache deferred to a measured need;
  - the `storage` module row: inputs and outputs from contracts/storage-module.md, buckets only;
  - the handover table row: `media_buckets`, `media_s3_endpoint`, `object_storage_namespace`, and the `pons-media-*-s3` secrets;
  - the Secrets paragraph: the S3 key is no longer an output;
  - link spec 007 from the build order.
- [X] T042 [P] Update the "Current state" paragraph in `CLAUDE.md`. Spec 007 is in code:
  - `modules/storage`, `modules/storage-service-identity`, `stacks/prod/media.tf`;
  - `ai-media-prod` with 30-day versions and `ai-media-staging`;
  - the 15 GiB alarm;
  - `scripts/media-proof.sh`;
  - the prod key without `OBJECT_VERSION_DELETE`.

  Owner steps: the bootstrap apply, the prod apply, the proofs and the day-32 check. Linked pons work: app S3 configuration per Compose project.
- [X] T043 [P] Create `docs/proofs/0007-prod-media-storage.md` in the format of `docs/proofs/0006-prod-mysql.md`:
  - part 1: PR 1's apply result;
  - part 2: rows for quickstart §4.1–4.5, with empty Result columns;
  - part 3: the day-32 cleanup row and the R7 metric comparison row.
- [ ] T044 Open PR 2, titled "Add private media stores for prod and staging, with 30-day version history on prod (no spend)". Its body covers:
  - plan counts `5 to add, 0 to change, 0 to destroy`;
  - cost 0 USD (free 20 GB and 50,000 requests a month; the alarm and budget as guards);
  - uat test: not required;
  - rollback: revert with `allow-destroy` while the buckets are empty, otherwise a migration first;
  - the linked pons change;
  - the T039 results.

  Confirm the `allow-destroy` guard reports nothing destroyed or replaced.
- [X] T045 (owner) Before merging, check that neither bucket name already exists: `oci os bucket get -bn ai-media-prod` and `-bn ai-media-staging` both return 404. If one exists, adopt it with an `import` block in a follow-up PR (constitution I). Then merge PR 2 and start `apply.yml` with root `prod` and counts `5/0/0`. If the apply fails on a verify item (research R3, R6), apply that item's fallback in a follow-up PR and note it in research.md. Done 2026-12-09: R6's fallback was needed (#49); see research.md R6 outcome.
- [ ] T046 (owner) Run quickstart §4.1–4.5 and fill in `docs/proofs/0007-prod-media-storage.md`:
  - settings and lifecycle read back, and the service-gateway route (spec FR-005);
  - `PONS_PROFILE=<pons> scripts/media-proof.sh`, with every row passing and no key on screen;
  - `scope-proof.yml` anonymous rows for the media buckets, and the `uat` and `dev-operator` rows refusing the `pons-media-*-s3` reads;
  - the next prod plan empty;
  - the alarm listed.

  After data exists for a few hours, do the R7 metric comparison and apply the fallback if the sum is wrong. Commit the proof by PR ("Record the prod media storage proofs (no live change)").
- [ ] T047 (owner) On or after day 32 from T046, list `proof/` versions in `ai-media-prod`. Confirm the proof's previous versions are gone (SC-004), and record it in the proof's part 3.

---

## Dependencies & Execution Order

- **Phase 2 (PR 1)** is independent of Phase 1 and can be built in parallel. It must be **applied**
  (T010) before PR 2 merges (T045), because the lifecycle policy needs PR 1's service policy.
- **Phase 1** → US1 (Phase 3) → US4 (Phase 6). Both edit `modules/storage/main.tf` and
  `variables.tf`.
- **US3 (Phase 5)** needs US1's bucket resource. T022 edits the same test run as T011, so it follows
  T011. T024 is independent.
- **US2 (Phase 4)** needs nothing from Terraform. T020 can start at any time, and T030 and T033
  extend the same script after it.
- **US5 (Phase 7)** needs US1's outputs.
- **US6 (Phase 8)** needs Phase 1 only. T035 adds the `alarm_id` output after T016.
- **US7 (Phase 9)** needs Phases 3–8 done.
- **Phase 10** needs everything; T045–T047 are owner steps after merge.

Story completion order: US1 → US4, with US3, US5 and US6 alongside, and US2 at any time, then US7.

## Parallel Examples

- **PR 1 alongside PR 2 Setup**: T003–T005 while T001–T002 run.
- **US1 tests**: T011, T012 and T013 together (two files; the module runs are independent blocks).
- **US4 tests**: T025, T026 and T027 together.
- **US2 and US6**: T020–T021 (script) alongside T034–T035 (alarm): different files.
- **Docs**: T036 and T040 both touch `docs/runbook.md`; write them in one sitting. T041, T042 and
  T043 are in parallel.

## Implementation Strategy

- **MVP**: Phase 1, Phase 3 (US1), Phase 5 (US3) and Phase 6 (US4). Private stores with prod
  history. US3 and US4 are part of the MVP because a public store, or a prod store without history,
  must never be applied: do not apply before Phase 6 is done.
- **Then**: US6 (alarm) and US5 (no key exposure, rotation documented). Both are required in the
  same change (constitution VII, X), so PR 2 is not opened without them.
- **Then**: the US2 proof script, the US7 sweep, and Phase 10.
- **One apply per PR**: PR 1 (bootstrap) → PR 2 (prod) → proofs → day-32 check. Never `-target`,
  never partial applies.
