---

description: "Task list for Bootstrap and the Change Pipeline"
---

# Tasks: Bootstrap and the Change Pipeline

**Input**: Design documents from `specs/001-bootstrap-change-pipeline/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Included. FR-003 requires an automated test suite that runs only on plans and mocks
(`terraform test`, `mock_provider`, `command = plan`). Real-resource proofs (FR-028) are
owner-run procedures, never part of the automated suite.

**Organization**: Tasks are grouped by user story so each story can be built and tested on its own.

**Owner-run tasks** are marked **⚠ OWNER**. They change or touch real resources and MUST NOT run
without the owner's explicit approval for that specific step (constitution, Agent Working
Agreements). Agents never read or print `*.tfvars`, state, private keys or `.env*`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Which user story this task belongs to (US1–US5)

## Path Conventions

Infrastructure repository: `bootstrap/` (root), `modules/<name>/`, `.github/workflows/`,
`scripts/`, `docs/`, per plan.md "Source Code".

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Repository skeleton and the spec deltas found in planning

- [X] T001 Once the owner confirms deltas D1–D3 (plan.md "Spec deltas"), amend specs/001-bootstrap-change-pipeline/spec.md: add the two read-only plan identities to FR-011/FR-012 and the `*-plan` environments to FR-025 (D1); extend FR-017 so pons may read instances and VNICs in `ai:prod`, `ai:uat`, `ai:dev` and inspect compartments (D2); note in US4 scenario 5 and FR-028 that bucket-to-bucket denial is proven in briefs 7 and 8 (D3). If any delta is rejected, stop and revisit plan.md before continuing
- [X] T002 Add a seventh module `alert-topic` (ONS topic + email subscription, needed so bootstrap's alarms have a destination without a resource in the root) to the plan.md "Source Code" tree and Scale/Scope in specs/001-bootstrap-change-pipeline/plan.md
- [X] T003 Create the directory skeleton: bootstrap/keys/, bootstrap/tests/, modules/{compartment,state-store,vault,ci-identity,server-identity,cloudflare-token,alert-topic}/tests/, .github/workflows/, scripts/, docs/proofs/, docs/adr/ (add `.gitkeep` where empty)
- [X] T004 [P] Create .gitignore ignoring `*.tfvars` (but not `*.tfvars.example`), `*.tfstate`, `*.tfstate.*`, `.terraform/`, `*.tfplan`, `tfplan`, `crash.log`, `.env*`, `*.pem` except `bootstrap/keys/*.pub.pem`; keep `.terraform.lock.hcl` tracked
- [X] T005 [P] Create .terraform-version with the exact Terraform version chosen per research.md R1 (newest 1.x, at least 1.12)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Confirm the four provider behaviours the design depends on (research.md VERIFY items)
before any module is written. Docs and registry only; no cloud calls.

**⚠️ CRITICAL**: Phase 4 (US2) module work cannot start until these are recorded

- [X] T006 [P] Verify V1 in the OCI provider and IAM docs: legacy `oci_identity_user`, `oci_identity_group`, `oci_identity_dynamic_group`, `oci_identity_user_capabilities_management` work in an identity-domain tenancy (Default domain) under IAM policy `manage users/groups/dynamic-groups in tenancy`; record outcome or the fallback in specs/001-bootstrap-change-pipeline/research.md R5
- [X] T007 [P] Verify V2: policy conditions `target.group.name` (on group/membership permissions) and `target.policy.name` (on policy permissions) are supported; record outcome or fallback (and the Complexity Tracking residual risk) in specs/001-bootstrap-change-pipeline/research.md R5
- [X] T008 [P] Verify V3: pattern matching `target.secret.name = /server-*/` on `read secret-bundles`, and the `any {…}` list form for `pons_secret_names`; record in specs/001-bootstrap-change-pipeline/research.md R5
- [X] T009 [P] Verify V4 in the Cloudflare v5 registry docs: account-owned token resource name and schema, the permission-group lookup data source, the R2 bucket resource string, the permission group names for R2 object read/write, Pages edit, DNS, zone settings, registrar, Tunnel and Access; and the R2 S3 credential derivation (id + SHA-256 of value); record in specs/001-bootstrap-change-pipeline/research.md R9

**Checkpoint**: research.md has no open VERIFY item; module work can begin

---

## Phase 3: User Story 1 - Every commit and pull request is checked automatically (Priority: P1) 🎯 MVP

**Goal**: fmt, validate, tflint, trivy, terraform-docs and plan-and-mock tests run on every commit
and pull request, with no cloud credentials.

**Independent Test**: In a clean checkout with no credentials, plant one defect of each kind and
confirm each fails locally and in CI; a clean change passes (quickstart.md §1, SC-002, SC-003).

### Tests for User Story 1

- [X] T010 [P] [US1] Write modules/compartment/tests/compartment.tftest.hcl: `mock_provider "oci"`, every run `command = plan`; assert `enable_delete == false`, tags `stack` and `managed_by = "terra"` present, and an invalid name (uppercase, spaces) fails via `expect_failures` (data-model.md Compartment.name, Compartment.enable_delete). It must fail before T014 exists

### Implementation for User Story 1

- [X] T011 [P] [US1] Create .pre-commit-config.yaml with a pinned `antonbabenko/pre-commit-terraform` rev and hooks `terraform_fmt`, `terraform_validate`, `terraform_tflint` (`--config=__GIT_WORKING_DIR__/.tflint.hcl`), `terraform_trivy` (`--severity HIGH,CRITICAL --exit-code 1 --ignorefile .trivyignore.yaml`), `terraform_docs` (fail if a README would change); plus pinned `pre-commit-hooks` `check-merge-conflict`, `end-of-file-fixer`, `detect-private-key` (excluding `bootstrap/keys/*.pub.pem`) (research.md R2)
- [X] T012 [P] [US1] Create .tflint.hcl enabling the pinned `terraform` ruleset with preset `all` (typed and documented variables, unused declarations, pinned provider versions)
- [X] T013 [P] [US1] Create .trivyignore.yaml (empty list) with a header comment stating that every entry needs an `id`, a `paths` scope and a `statement` reason (FR-002); and .terraform-docs.yml (markdown table, inject between `<!-- BEGIN_TF_DOCS -->` / `<!-- END_TF_DOCS -->` in README.md)
- [X] T014 [US1] Create modules/compartment/{versions.tf,variables.tf,main.tf,outputs.tf}: inputs `name`, `parent_id`, `description`, `tags` (all typed, described; name validated lowercase `[a-z0-9-]`); one `oci_identity_compartment` with `enable_delete = false` and merged tags `managed_by = "terra"`; outputs `id`, `name` (data-model.md Compartment.name, Compartment.parent, Compartment.enable_delete). No provider block
- [X] T015 [US1] Generate modules/compartment/README.md with terraform-docs (header paragraph on purpose, then the injected table)
- [X] T016 [US1] Create scripts/run-tests.sh: for `bootstrap/` (if it exists) and each `modules/*/` containing `tests/`, run `terraform init -backend=false -input=false` then `terraform test`; exit non-zero on the first failure; refuse to run if any `OCI_*`, `CLOUDFLARE_*` or `TF_VAR_*` variable is set
- [X] T017 [US1] Create .github/workflows/checks.yml per contracts/ci-workflows.md `checks.yml`: triggers push + pull_request; `permissions: contents: read`; actions pinned by commit SHA; install pinned Terraform (from .terraform-version), tflint, trivy, terraform-docs, pre-commit; run `pre-commit run --all-files`, then `scripts/run-tests.sh` with `HTTPS_PROXY`/`HTTP_PROXY` set to an unroutable address (SC-003)
- [X] T018 [US1] Planted-defect validation (quickstart.md §1): on a throwaway branch, introduce each of the six defect kinds one at a time, confirm the local hook and `checks.yml` both fail and name the problem, delete the branch; record results in docs/proofs/0000-checks.md

**Checkpoint**: US1 complete; every later change is checked

---

## Phase 4: User Story 2 - Bootstrap lays a safe foundation, then hands itself to CI (Priority: P2)

**Goal**: `bootstrap/` creates compartments, vaults, state stores, identities, policies, keys and
Cloudflare tokens; first run from the laptop; state moved into its own store.

**Independent Test**: after the first run and state move, a harmless bootstrap change produces a
plan showing only that change (quickstart.md §2, §3, §5).

### Tests for User Story 2 (write first; each must fail before its module exists)

- [X] T019 [P] [US2] Write modules/state-store/tests/state_store.tftest.hcl: assert `access_type == "NoPublicAccess"`, `versioning == "Enabled"`, an alarm exists with severity `WARNING` and a body naming `docs/runbook.md#state-store-growth`; a bucket name outside the three allowed fails (data-model.md State store.name, State store.access_type, State store.versioning, State store.alarm)
- [X] T020 [P] [US2] Write modules/vault/tests/vault.tftest.hcl: assert vault type `DEFAULT`, key protection `SOFTWARE`, names `<env>-vault` / `<env>-secrets-key`, env outside {prod, uat, dev} fails (data-model.md Vault.name, Vault.type, Vault.master key)
- [X] T021 [P] [US2] Write modules/ci-identity/tests/ci_identity.tftest.hcl: capabilities disable console password, auth tokens, SMTP and DB credentials; API keys only when files are given; more than 3 key files fails; customer secret key only when enabled; vault secret written only when a vault is given (data-model.md Identity.name, Identity.capabilities, Identity.api_public_keys, Identity.customer_secret_key)
- [X] T022 [P] [US2] Write modules/server-identity/tests/server_identity.tftest.hcl: matching rule uses the input compartment id; the only grant is `read secret-bundles` in that compartment with the `server-*` condition (data-model.md Dynamic group.name, Dynamic group.matching rule, Dynamic group.grant)
- [X] T023 [P] [US2] Write modules/cloudflare-token/tests/cloudflare_token.tftest.hcl with `mock_provider "cloudflare"` and `"oci"`: token is account-owned; when a vault is given, a secret with the contracts/vault-secrets.md JSON shape is planned and the value is never an output except the sensitive one (data-model.md Cloudflare token.name, Cloudflare token.owner, Cloudflare token.delivery)
- [X] T024 [P] [US2] Write modules/alert-topic/tests/alert_topic.tftest.hcl: one topic, one EMAIL subscription; invalid email fails
- [X] T025 [US2] Write bootstrap/tests/invariants.tftest.hcl (mock providers, `command = plan`) asserting the data-model.md Permission rule invariants: no `all-resources` in `tenancy` or `ai`; `terraform-ci*` statements never name identity families, `ai:uat` or a bucket other than `terraform-state`; `terraform-uat` names only `ai:uat` (plus inspect compartments / read namespaces) and bucket `terraform-state-uat`; every object statement on a `terraform`-compartment bucket has a `target.bucket.name` condition; all three stores `NoPublicAccess` + versioned; every taggable resource carries `env`, `stack`, `managed_by`

### Implementation for User Story 2

- [X] T026 [P] [US2] Implement modules/state-store/{versions.tf,variables.tf,main.tf,outputs.tf}: `oci_objectstorage_bucket` + `oci_monitoring_alarm` on `StoredBytes[1h]{resourceDisplayName = "<name>"}.max() > threshold` (default 1 GiB), severity `WARNING`, body naming the runbook anchor (data-model.md State store.name, State store.compartment, State store.access_type, State store.versioning, State store.alarm); outputs `name`, `id`
- [X] T027 [P] [US2] Implement modules/vault/{versions.tf,variables.tf,main.tf,outputs.tf}: `oci_kms_vault` + `oci_kms_key` (AES, 32 bytes) (data-model.md Vault.name, Vault.type, Vault.master key); outputs `vault_id`, `key_id`, `management_endpoint`
- [X] T028 [P] [US2] Implement modules/ci-identity/{versions.tf,variables.tf,main.tf,outputs.tf}: user, group, membership, `oci_identity_user_capabilities_management`, one `oci_identity_api_key` per file in `api_public_key_files`, optional `oci_identity_customer_secret_key`, optional `oci_vault_secret` holding the S3 key JSON per contracts/vault-secrets.md, one `oci_identity_policy` from `policy_statements` in `policy_compartment_id` (data-model.md Identity.name, Identity.capabilities, Identity.api_public_keys, Identity.customer_secret_key); outputs `user_id`, `group_name`, `secret_id`
- [X] T029 [P] [US2] Implement modules/server-identity/{versions.tf,variables.tf,main.tf,outputs.tf}: `oci_identity_dynamic_group` `<env>-servers` + policy (data-model.md Dynamic group.name, Dynamic group.matching rule, Dynamic group.grant; condition form per T008 outcome)
- [X] T030 [P] [US2] Implement modules/cloudflare-token/{versions.tf,variables.tf,main.tf,outputs.tf}: account token from `policies` input (names per T009 outcome); optional `oci_vault_secret` with `access_key_id = token id`, `secret_access_key = sha256(token value)`, `endpoint`, `bucket` (data-model.md Cloudflare token.name, Cloudflare token.owner, Cloudflare token.policies, Cloudflare token.delivery); outputs `id`, `value` (sensitive), `secret_id`
- [X] T031 [P] [US2] Implement modules/alert-topic/{versions.tf,variables.tf,main.tf,outputs.tf}: `oci_ons_notification_topic` + EMAIL `oci_ons_subscription`; outputs `topic_id`
- [X] T032 [US2] Generate README.md for every module in modules/*/README.md with terraform-docs; run `scripts/run-tests.sh` until T019–T024 pass
- [X] T033 [US2] Create bootstrap/versions.tf (required_version from .terraform-version, providers pinned per research.md R1, no backend) and bootstrap/providers.tf (`oci` with optional `config_file_profile` for the laptop run and env-based API key auth in CI; `cloudflare` from `CLOUDFLARE_API_TOKEN` = token-creator)
- [X] T034 [US2] Create bootstrap/variables.tf: `tenancy_ocid`, `region`, `oci_profile` (nullable), `cloudflare_account_id`, `alert_email` (validated), `pons_secret_names` (list, validated `pons-*`), `zone_ids` for the everyday token; every variable typed, described and validated where costly
- [X] T035 [US2] Create bootstrap/main.tf: compartments `ai`, `terraform` (tenancy root) and `prod`, `uat`, `dev` (under `ai`) via modules/compartment; vaults per env via modules/vault; `alert-topic`; `oci_objectstorage_namespace` data source; three state stores via modules/state-store (data-model.md Compartment.parent, State store.name); tags `env = "shared"`, `stack = "bootstrap"`, `managed_by = "terra"` passed to every module
- [X] T036 [US2] Create bootstrap/identities.tf: modules/ci-identity calls for `terraform-ci`, `terraform-ci-plan`, `terraform-identity`, `terraform-identity-plan`, `terraform-uat`, `dev-operator`, `pons`, `app-storage-prod`, `app-storage-staging` with the policy statements of research.md R5 (plan identities per D1, pons inventory per D2, guard conditions per T007) and key files from `bootstrap/keys/` (data-model.md Identity.holder); media-storage identities write `pons-media-<env>-s3` into the prod vault
- [X] T037 [US2] Create bootstrap/server-identities.tf: modules/server-identity for prod, uat, dev using the compartment module outputs (no hard-coded OCIDs)
- [X] T038 [US2] Create bootstrap/cloudflare.tf: modules/cloudflare-token for `everyday` (zones/products of research.md R9), `r2-backup-prod` and `r2-backup-staging` (one bucket each, written to the prod vault as `pons-r2-backup-<env>`), `pages-deploy` (Pages edit only)
- [X] T039 [US2] Create bootstrap/outputs.tf per contracts/bootstrap-outputs.md (all outputs except `key_inventory`, which is T061); only `everyday_cloudflare_token` and `pages_deploy_token` sensitive
- [X] T040 [US2] Create bootstrap/terraform.tfvars.example with placeholder values and comments for every variable
- [X] T041 [US2] Run `scripts/run-tests.sh` and `pre-commit run --all-files` until T025 and all checks pass; regenerate bootstrap/README.md docs section
- [X] T042 [US2] Write bootstrap/README.md: manual prerequisites checklist (FR-009, research.md R13: accounts, Pay As You Go, home region, owner profile, hand-made token-creator with its exact permissions), key generation (`openssl genrsa` / public key into `bootstrap/keys/<identity>-<yyyymm>.pub.pem`), first run, state move, deleting local state only after a zero-change CI plan, recovery from lost local state (import blocks, never hand edits)
- [X] T043 [P] [US2] Create docs/runbook.md with entries `#state-store-growth` (severity WARNING), `#lock-stuck` (confirm no run active, then `terraform force-unlock` with the lock id; never `-lock=false`), `#state-restore` (restore a previous object version), `#vault-deletion` (cancel a scheduled deletion)
- [X] T044 [P] [US2] Write README.md (repo root): what terra is, layout, links to bootstrap/README.md, docs/runbook.md and the GitHub settings checklist, the checks/tests commands
- [X] T045 [US2] ⚠ OWNER: generate one key pair per API-key identity locally, commit only the public halves to bootstrap/keys/ (data-model.md Identity.api_public_keys), keep private halves out of the repo
- [X] T046 [US2] ⚠ OWNER: first apply from the laptop per quickstart.md §2 (plan reviewed, then apply of the saved plan); confirm the ONS email subscription; record resource counts in docs/proofs/0001-bootstrap-scope.md under "First run"
- [X] T047 [US2] Create bootstrap/backend.tf (`backend "oci"`, bucket `terraform-state-bootstrap`, key `bootstrap/terraform.tfstate`, credentials as partial config only) and ⚠ OWNER: run `terraform init -migrate-state` per quickstart.md §3; confirm a local `plan` shows no changes; keep the local state until T054
- [X] T048 [US2] ⚠ OWNER: store proof per quickstart.md §7 (anonymous access denied on all three stores; versioning shows two versions of a scratch object in `terraform-state-uat`, then cleaned up); record in docs/proofs/0001-bootstrap-scope.md under "Stores" (FR-028b, SC-006)

**Checkpoint**: foundation exists in the cloud; bootstrap state lives in its store

---

## Phase 5: User Story 3 - Every change flows PR → posted plan → owner approval → apply (Priority: P2)

**Goal**: plans posted on pull requests with read-only credentials; applies only from `main` after
the owner approves, one GitHub Environment per credential.

**Independent Test**: a PR touching bootstrap gets a plan comment; after merge the apply waits for
approval; rejecting it changes nothing; two concurrent plans never run together (quickstart.md §5, §6).

### Implementation for User Story 3

- [X] T049 [P] [US3] Create scripts/changed-roots.sh: from a base and head ref, print the roots to plan (`bootstrap/**` and modules used by bootstrap → `bootstrap`; `stacks/<s>/**` → `<s>` for later briefs), per contracts/ci-workflows.md `plan.yml` root detection
- [X] T050 [P] [US3] Create scripts/plan-comment.sh: from `terraform show -no-color tfplan` output build the comment of contracts/ci-workflows.md (`### plan: <root>`, counts line, replaced/destroyed addresses, collapsed full plan, size cap with artifact note); never print sensitive values
- [X] T051 [US3] Create .github/workflows/plan.yml per contracts/ci-workflows.md `plan.yml`: same-repo PRs only; matrix over changed roots; environment `identity-plan` for bootstrap, `everyday-plan` for stacks (data-model.md Approval environment.name); `-lock-timeout=5m`, never `-lock=false` or `-target`; sticky comment; `concurrency: tfstate-<root>`, `cancel-in-progress: false`; `permissions: contents: read, pull-requests: write`; private key written to `$RUNNER_TEMP` and removed in an `always()` step
- [X] T052 [US3] Create .github/workflows/apply.yml per contracts/ci-workflows.md `apply.yml` (without the `replace` input, added in T060): push to `main` + `workflow_dispatch` with `root`; plan to file, show in job summary, apply job in `identity-apply` / `everyday-apply` (data-model.md Approval environment.reviewers / branches) applies the saved plan only; shared concurrency group
- [X] T053 [US3] Write docs/github-settings.md (linked from README.md): branch protection on `main`, the six environments with secrets, reviewers and deployment-branch rules (data-model.md Approval environment.name, Approval environment.secrets, Approval environment.reviewers / branches; research.md R7), fork-workflow approval, default `GITHUB_TOKEN` read-only
- [ ] T054 [US3] ⚠ OWNER: apply docs/github-settings.md by hand and place credentials per quickstart.md §4; open the PR containing bootstrap/backend.tf, approve the `identity-plan` run, confirm `No changes.`, then delete the local `bootstrap/terraform.tfstate*` and plan files (FR-008)
- [ ] T055 [US3] ⚠ OWNER: pipeline proof per quickstart.md §5 (description-only PR → plan comment shows 1 to change → merge → apply waits → reject leaves it unapplied → re-run and approve); record in docs/proofs/0001-bootstrap-scope.md under "Pipeline"
- [ ] T056 [US3] ⚠ OWNER: lock proof per quickstart.md §6 (two concurrent plans with `-lock-timeout=0s`, then `2m`); record in docs/proofs/0001-bootstrap-scope.md under "Lock" (FR-028a, SC-005)

**Checkpoint**: every change now goes PR → plan → approval → apply

---

## Phase 6: User Story 4 - A leaked credential opens as little as possible (Priority: P3)

**Goal**: recorded proof that every credential is denied just outside its scope and allowed inside it.

**Independent Test**: `scope-proof.yml` passes every case in quickstart.md §8 (SC-004).

### Implementation for User Story 4

- [X] T057 [P] [US4] Create scripts/scope-proof.sh `<identity>`: the denied/allowed cases of quickstart.md §8 using the OCI CLI (and `curl` for anonymous); only reads or creates that must be denied; any unexpectedly successful create is deleted immediately and fails the run; prints a `case | expected | actual | pass` markdown table
- [X] T058 [US4] Create .github/workflows/scope-proof.yml per contracts/ci-workflows.md `scope-proof.yml`: `workflow_dispatch` only, one job per environment, table to job summary, non-zero exit on any failed case
- [ ] T059 [US4] ⚠ OWNER: run scope-proof.yml (approving gated jobs); commit the summary to docs/proofs/0001-bootstrap-scope.md under "Scopes"; any failure is fixed in bootstrap/identities.tf through a PR and the proof re-run

**Checkpoint**: FR-028 complete; other stacks may now have their first real apply

---

## Phase 7: User Story 5 - Keys are rotated on schedule and on suspicion (Priority: P4)

**Goal**: yearly rotation appears in a reviewed plan; immediate rotation is one approved run;
procedures documented.

**Independent Test**: rotation drill of one API key and one issued token in under 30 minutes each,
consumer keeps working, old key rejected (quickstart.md §9, SC-007).

### Tests for User Story 5

- [X] T060 [P] [US5] Extend modules/cloudflare-token/tests/ and modules/ci-identity/tests/ to assert each issued token and customer secret key has a 365-day `time_rotating` in `replace_triggered_by` (data-model.md Cloudflare token.rotation)

### Implementation for User Story 5

- [X] T061 [US5] Add `hashicorp/time` `time_rotating` (365 days) with `replace_triggered_by` to modules/cloudflare-token/main.tf and to the customer secret key in modules/ci-identity/main.tf; expose `created` and `rotate_by` outputs; add `key_inventory` to bootstrap/outputs.tf per contracts/bootstrap-outputs.md, including API keys (created date from `time_created`) (FR-030)
- [X] T062 [US5] Add the `replace` input to .github/workflows/apply.yml (bootstrap only; each line validated as a resource address by regex; passed as `-replace=<addr>` to the saved plan) per contracts/ci-workflows.md `apply.yml`
- [X] T063 [US5] Write the rotation section of README.md and bootstrap/README.md: a table per key kind (API key: new `.pub.pem` PR → apply → swap secret → removal PR, 3-key limit; customer secret key / Cloudflare tokens: `replace` run, 2-key limit; token-creator: by hand in Cloudflare then update `identity-apply`); "exposure: rotate first, before anything else"; yearly reminder from `key_inventory` (data-model.md Key lifecycle)
- [X] T064 [P] [US5] Add `#key-exposure` to docs/runbook.md (severity CRITICAL: which key, rotate per README, check OCI Audit for use of the old key, record the incident)
- [ ] T065 [US5] ⚠ OWNER: rotation drill per quickstart.md §9 (`terraform-ci-plan` API key and `r2-backup-staging` token); record durations and results in docs/proofs/0001-bootstrap-scope.md under "Rotation"

**Checkpoint**: all user stories complete

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T066 [P] Update the stale bootstrap, state and global-stack sections of terra Infrastructure Repository Build Guide.md (three state stores, `terraform` compartment, compartments and vaults now in bootstrap, state no longer kept in a password manager) per constitution Definition of done
- [X] T067 [P] Update CLAUDE.md "Commands" with `scripts/run-tests.sh` and the scope-proof workflow
- [X] T068 Run `terraform providers lock -platform=linux_arm64 -platform=linux_amd64` in bootstrap/ and every module with providers, commit the lock files
- [X] T069 Run `pre-commit run --all-files` and `scripts/run-tests.sh`; confirm trivy shows no new HIGH/CRITICAL and every README is current
- [ ] T070 Walk quickstart.md end to end against the recorded proofs in docs/proofs/0001-bootstrap-scope.md; confirm SC-001 to SC-008 each has evidence; open the PR titled "Bootstrap: state stores, identities and the approval pipeline (0 USD/month)" stating cost, stacks affected and "no uat test (not server-level)"

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none. T001 waits for the owner's confirmation of D1–D3
- **Foundational (Phase 2)**: after Setup; blocks US2 module work (not US1)
- **US1 (Phase 3)**: after Setup only; can run in parallel with Phase 2
- **US2 (Phase 4)**: after Phase 2 and US1 (checks guard the bootstrap code)
- **US3 (Phase 5)**: workflow files (T049–T053) can be written after US1; T054–T056 need T047
- **US4 (Phase 6)**: T057–T058 after US2 code; T059 after T054
- **US5 (Phase 7)**: T060–T064 after US2 code and T052; T065 after T054
- **Polish (Phase 8)**: after all stories

### User Story Dependencies

- **US1 (P1)**: independent; the MVP
- **US2 (P2)**: needs US1's checks
- **US3 (P2)**: workflows independent; its proofs need US2's first run
- **US4 (P3)**: needs US2's identities and US3's environments
- **US5 (P4)**: needs US2's keys and US3's apply workflow

### Within Each User Story

- Tests are written first and fail before the module or root code exists
- Modules before the root that calls them; root code before owner-run steps
- ⚠ OWNER steps in quickstart order: keys → first run → state move → stores proof → GitHub settings + zero-change CI plan → pipeline proof → lock proof → scope proof → rotation drill

### Parallel Opportunities

- T004, T005; T006–T009; T010–T013
- US2 tests T019–T024 together; then module implementations T026–T031 together (separate directories)
- T043, T044 alongside the root files
- T049, T050 together; T057 alongside T058's prep
- T066, T067 together

---

## Parallel Example: User Story 2

```bash
# Module tests together:
Task: "Write modules/state-store/tests/state_store.tftest.hcl"
Task: "Write modules/vault/tests/vault.tftest.hcl"
Task: "Write modules/ci-identity/tests/ci_identity.tftest.hcl"
Task: "Write modules/server-identity/tests/server_identity.tftest.hcl"
Task: "Write modules/cloudflare-token/tests/cloudflare_token.tftest.hcl"
Task: "Write modules/alert-topic/tests/alert_topic.tftest.hcl"

# Then the modules together:
Task: "Implement modules/state-store"   Task: "Implement modules/vault"
Task: "Implement modules/ci-identity"   Task: "Implement modules/server-identity"
Task: "Implement modules/cloudflare-token"   Task: "Implement modules/alert-topic"
```

---

## Implementation Strategy

### MVP First (User Story 1 only)

1. Phase 1 Setup, then Phase 3 US1 (Phase 2 can run alongside)
2. **STOP and VALIDATE**: planted-defect check (T018)
3. Merge: every later change is now checked

### Incremental Delivery

1. US1 → checks on every commit (no cloud needed)
2. US2 code + tests → reviewed, all mocks green → owner's first run and state move
3. US3 → pipeline live; bootstrap now changes only through CI
4. US4 → scope proof recorded; other briefs may start their first apply
5. US5 → rotation automated and drilled

### Owner gates

Every ⚠ OWNER task stops the agent: it states the exact command, the stack and what will change,
and waits for the owner's explicit approval before anything real is touched.

---

## Notes

- [P] tasks = different files, no dependencies on incomplete tasks
- Never use `terraform state` subcommands, `-lock=false`, `-target`, or `-auto-approve` outside the saved-plan apply
- Commit after each task or logical group; one PR for this feature unless the owner prefers US1 separately
