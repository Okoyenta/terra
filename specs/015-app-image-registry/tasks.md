---

description: "Task list for spec 015, app image registry"
---

# Tasks: App Image Registry

**Input**: Design documents from `specs/015-app-image-registry/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Requested by the spec (FR-014, FR-023, FR-024). Test tasks come before the code they cover and
must fail first.

**Organization**: by user story, in the order of the three pull requests of research R10. PR 1 (bootstrap)
holds the credentials, so US3 is built there; PR 2 holds everything that needs a repository. Steps marked
`(owner)` use real keys, accounts or resources; an agent never runs them. Every apply needs the owner's
go-ahead for that apply.

| Pull request | Root | Phases |
|---|---|---|
| PR 1 | `bootstrap` | 1, 2, 3 (US3) |
| PR 2 | `prod` + clean-up workflow | 4 (US4), 5 (US1), 6 (US2), 7 (US5), 8 (US6), 9 (US7), 10 (US8), 11 |
| PR 3 | none | 12, the proof record |

**Owner gate**: the clean-up workflow and its third identity are the alternative spec FR-013 requires the
owner to approve (plan.md Complexity Tracking). T004 records that approval; T012 and Phase 7 wait for it.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: the user story from spec.md (US1–US8)

---

## Phase 1: Setup

- [X] T001 Create branch `015-app-image-registry-1-bootstrap` from `main`, carrying `specs/015-app-image-registry/`
- [X] T002 Create `docs/proofs/0015-app-image-registry.md` with empty result tables for the applies and the 16 proofs of `specs/015-app-image-registry/quickstart.md`, and one row for each of V1–V8 in `specs/015-app-image-registry/research.md`
- [X] T003 (owner) Generate the `registry-cleanup` API key pair as in runbook `login-key-rotate`; commit only the public half as `bootstrap/keys/registry-cleanup-<yyyymm>.pub.pem` Done 2026-12-15: `bootstrap/keys/registry-cleanup-202612.pub.pem` (#95), key created by #96 (run 49644554356).
- [X] T004 (owner) Record in `docs/proofs/0015-app-image-registry.md` the owner's approval (or refusal) of the clean-up workflow and `registry-cleanup` identity (research R5); on refusal, stop and return spec FR-011/FR-013 to `/speckit-clarify`

---

## Phase 2: Foundational (PR 1, blocks every story)

**Purpose**: identities may hold auth tokens through one reviewed path, and the everyday credentials may manage repositories in `ai:prod` (research R3, R4, R10).

- [X] T005 [P] In `modules/ci-identity/tests/`, add failing runs: `auth_tokens` accepts 1–2 distinct labels matching `data-model.md` Token labels.list and refuses 3, duplicates and bad characters; `auth_token_secret` requires `auth_tokens`, a name valid for its reader, and writes the token of the label in `data-model.md` Token labels.delivered; `can_use_auth_tokens` is true only when `auth_tokens` is non-empty; `credential_types` reports `auth-token`; `keys` lists each token with a rotate-by date one year after creation
- [X] T006 Add `auth_tokens` (list of labels) and `auth_token_secret` (`compartment_id`, `vault_id`, `key_id`, `secret_name`, `registry`, `username`, `repository_prefix`) to `modules/ci-identity/variables.tf`, `oci_identity_auth_token.this` per label and `oci_vault_secret.auth_token` writing the JSON of `data-model.md` Secrets in `modules/ci-identity/main.tf` (content wrapped in `sensitive()`, `depends_on` the capabilities resource), and `auth_token_secret_id` in `modules/ci-identity/outputs.tf`; T005 passes; regenerate `modules/ci-identity/README.md`
- [X] T007 [P] In `bootstrap/tests/invariants.tftest.hcl`, add failing runs: `terraform-ci` holds `manage repos in compartment ai:prod` and `terraform-ci-plan` holds `read repos in compartment ai:prod`, and neither holds `repos` in `ai:dev` or `ai:uat`; no identity other than `registry-publish` and `registry-fetch` may use auth tokens (FR-010)
- [X] T008 Add the two `repos` statements to `terraform-ci` and `terraform-ci-plan` in `bootstrap/identities.tf`, outside `everyday_families`; T007's first run passes
- [X] T009 [P] Add `registry_publish_tokens` and `registry_fetch_tokens` (type `list(string)`, default `["1"]`, validation per `data-model.md` Token labels.list) to `bootstrap/variables.tf`, and pass `TF_VAR_registry_publish_tokens: ${{ vars.REGISTRY_PUBLISH_TOKENS || '["1"]' }}` and `TF_VAR_registry_fetch_tokens` likewise in `.github/workflows/plan.yml` and `.github/workflows/apply.yml`

**Checkpoint**: the module and the pipeline can carry tokens; no registry identity exists yet.

---

## Phase 3: User Story 3 - A leaked credential gives little away (Priority: P1) — PR 1

**Goal**: the publishing, fetching and clean-up identities exist with the narrowest rights Oracle offers, one credential type each, and only the right readers for their secrets.

**Independent Test**: `bootstrap` plan adds 3 identities, 2 tokens, 2 secrets and changes only pons's and the everyday policies; invariants pass; after the apply, quickstart proofs 10 and 11.

### Tests for User Story 3

- [X] T010 [P] [US3] In `bootstrap/tests/invariants.tftest.hcl`, add failing runs for the rights in research R4, R5 and R8: `registry-fetch` holds only `read repos` with `target.repo.name = /fabrica*/` in `ai:prod`; `registry-publish` holds `manage repos` limited to INSPECT/READ/UPDATE and excluding `DeleteContainerImage`, `RemoveContainerVersion`, `RestoreContainerImage`, with no REPOSITORY_CREATE, DELETE or MANAGE; `registry-cleanup` may UPDATE only as `DeleteContainerImage`, read only buckets `ai-media-prod` and `ai-media-staging`, and publish to topics in `ai:prod`; none names `ai:dev`, `ai:uat` or the tenancy; credential types are exactly `auth-token`, `auth-token`, `api` (`data-model.md` Identities); `pons` reads `pons-registry-fetch`, `pons-uat-dev` does not, and no identity's statements name `registry-publish`
- [X] T011 [P] [US3] Write `scripts/tests/registry.test.sh`, failing at first: no output of `bootstrap` or `stacks/prod` carries a token (only `*_secret_id`, host, namespace, repositories); a sample plan line `token = "…"` and `"old" -> "new"` comes out of `scripts/plan-comment.sh --redact-only` with no part of the token; `pons-registry-fetch` is in both `pons_secret_names` (`bootstrap/variables.tf`) and `pons_prod_secrets` (`scripts/scope-proof.sh`)

### Implementation for User Story 3

- [X] T012 [US3] Add identities `registry-publish`, `registry-fetch` (`api = false`) and `registry-cleanup` (`api = true`) to `bootstrap/identities.tf` with the statements of research R4, R5, R8 and a comment on V3/V4 fallbacks; wire `auth_tokens` and `auth_token_secret` in `module "identity"` (secret names `registry-publish` and `pons-registry-fetch` per `data-model.md` Identities, `registry` = `ocir.${var.region}.oci.oraclecloud.com`, `username` = `<namespace>/<identity>` per `data-model.md` Secrets, `repository_prefix` = `<namespace>/fabrica/`); waits for T003 and T004; T010 passes
- [X] T013 [US3] Add `pons-registry-fetch` to `pons_secret_names` in `bootstrap/variables.tf` and to `pons_prod_secrets` in `scripts/scope-proof.sh`; describe the three identities in `bootstrap/outputs.tf` (`registry-publish` = "prod vault secret registry-publish, copied by the owner into fabrica", `registry-fetch` = "prod vault secret pons-registry-fetch", `registry-cleanup` = "GitHub environment registry-cleanup"); T011 passes
- [X] T014 [P] [US3] Update `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md` (two new secrets, their fields and readers) and `specs/001-bootstrap-change-pipeline/data-model.md` (auth tokens allowed for `registry-publish` and `registry-fetch` only)
- [X] T015 [US3] Run `scripts/run-tests.sh` and `pre-commit run --all-files`; open PR 1 "Add the image registry credentials and let the pipeline manage repositories (no spend)", stating 0 USD and the expected counts
- [X] T016 (owner) Merge PR 1 and apply `bootstrap` (done 2026-12-15, #93, run 49633276497: 19/3/0); put the `registry-cleanup` private key in a new GitHub environment `registry-cleanup` (`main` only, no reviewer); record the run and V5 (is `token` shown as sensitive in the plan) in `docs/proofs/0015-app-image-registry.md` Done 2026-12-15: `registry-cleanup` environment set (`main` only, OCI set, `PROD_COMPARTMENT_ID`).

**Checkpoint**: credentials exist and are scoped; there is nothing yet to publish to.

---

## Phase 4: User Story 4 - Nobody without a credential can see the registry (Priority: P1) — PR 2

**Goal**: the private repositories exist, built from one app list.

**Independent Test**: `terraform test` in `modules/registry` and `stacks/prod`; quickstart proof 9.

- [X] T017 Create branch `015-app-image-registry-2-prod` from `main` after PR 1 is applied
- [X] T018 [P] [US4] Write `modules/registry/tests/registry.tftest.hcl` (mocked), failing at first: one repository per app with `display_name` per `data-model.md` Repository.display_name, `is_public` per `data-model.md` Repository.is_public, `is_immutable` per `data-model.md` Repository.is_immutable, tags per `data-model.md` Repository.freeform_tags and a readme per `data-model.md` Repository.readme; app names per `data-model.md` App list.key and descriptions per `data-model.md` App list.value are validated (bad name and empty description fail); outputs `host`, `namespace`, `repositories`
- [X] T019 [US4] Create `modules/registry/{versions,variables,main,outputs}.tf` (inputs `env`, `compartment_id`, `region`, `apps`, `tags`; `oci_artifacts_container_repository.this` per app; namespace from `data.oci_objectstorage_namespace`); T018 passes; generate `modules/registry/README.md`
- [X] T020 [US4] Add `stacks/prod/registry.tf` calling `modules/registry` with the single app `pons-test` (`data-model.md` App list), and outputs `registry_host`, `registry_repositories`, `registry_fetch_secret_id` (looked up by name in the prod vault, as the other `*_secret_id` outputs are) in `stacks/prod/outputs.tf`
- [X] T021 [P] [US4] Extend `stacks/prod/tests/prod.tftest.hcl`: exactly one repository, private, named `fabrica/pons-test`; outputs carry no token

**Checkpoint**: private repository in code; publishing and fetching are proved after the apply.

---

## Phase 5: User Story 1 - fabrica's release job publishes a version (Priority: P1) — PR 2

**Goal**: fabrica knows what it gets and what it must do; the proof script exercises publishing.

**Independent Test**: quickstart proofs 1–6.

- [X] T022 [P] [US1] Write `docs/fabrica/image-registry.md` from `specs/015-app-image-registry/contracts/fabrica-publishing.md` (single-platform arm64, release labels never reused, deploy label moves per `data-model.md` Deploy label moves, fingerprint handover, rotation steps)
- [X] T023 [US1] Write `scripts/registry-proof.sh` (owner-run, laptop; `crane`, OCI CLI, `jq`, `ssh`, `cloudflared`): reads both tokens from the vault into shell variables (owner profile for `registry-publish`, `PONS_PROFILE` for `pons-registry-fetch`), passes them on standard input only, honours `SECRET_STAGE=PREVIOUS`, and prints `case | expected | actual` for proofs 1–9 and 11 of quickstart.md; add `scripts/tests/registry-proof.test.sh` checking with a stub `crane`/`oci` that no token reaches an argument, a file or the output

---

## Phase 6: User Story 2 - A production server fetches a version through pons (Priority: P1) — PR 2

**Goal**: pons's contract and the fetch proof from `prod-app`.

**Independent Test**: quickstart proofs 7, 8 and 10.

- [X] T024 [P] [US2] Write `docs/pons/image-registry.md` from `specs/015-app-image-registry/contracts/pons-registry-fetch.md`; add `pons-registry-fetch` to `docs/pons/credentials.md`
- [X] T025 [US2] In `scripts/registry-proof.sh`, the fetch case runs on `prod-app` over Access SSH with a registry-protocol client in `curl` (token endpoint, manifest by fingerprint, one layer, digest compared), the credential on standard input; it also prints the registry host's resolved addresses and the route table's service CIDR for V8

---

## Phase 7: User Story 5 - Old versions go, versions in use stay (Priority: P1) — PR 2

**Goal**: the daily clean-up applies `data-model.md` Clean-up rule and never removes a kept version. Waits for T004.

**Independent Test**: `scripts/tests/registry-cleanup.test.sh` offline; quickstart proof 12.

### Tests for User Story 5

- [X] T026 [P] [US5] Record listing fixtures in `scripts/tests/fixtures/registry/` (shape of `oci artifacts container image list --all` JSON): an old `prod`-labelled image last pulled a year ago; 8 labelled images of mixed ages; untagged images old and new; a repository holding an image index; a listing without media types; a non-`fabrica/` repository
- [X] T027 [US5] Write `scripts/tests/registry-cleanup.test.sh`, failing at first, with a stub `oci`: decisions match `data-model.md` Clean-up rule items 1–4 on each fixture; the `MAX_DELETIONS` and all-labelled guards stop the run with no delete; dry run deletes nothing; non-`fabrica/` repositories are never touched; `.github/workflows/registry-cleanup.yml` keeps its schedule and `KEEP_NEWEST >= 5`, `MIN_AGE_DAYS >= 30` and all four deploy labels (FR-014)

### Implementation for User Story 5

- [X] T028 [US5] Write `scripts/registry-cleanup.sh` (`usage: registry-cleanup.sh [--dry-run] <compartment_id>`; constants from the environment per `data-model.md` Clean-up rule; prints one line per image: repository, label(s), fingerprint, decision, reason; exit 0 done, 1 guard stopped, 2 API error); T027 passes
- [X] T029 [US5] Write `.github/workflows/registry-cleanup.yml`: schedule `30 3 * * *` and `workflow_dispatch` with inputs `dry_run`, `min_age_days`, `warn_gib`; environment `registry-cleanup`; OCI config from the environment secret via `scripts/ci-oci-config.sh`; runs the clean-up, then the storage check (Phase 9); removes credentials in an `always()` step
- [X] T030 [P] [US5] Add runbook entries `registry-cleanup-failed` and `registry-image-restore` (48-hour undelete with an owner credential, rebuild the same release in fabrica, or roll forward to a kept version) to `docs/runbook.md`

---

## Phase 8: User Story 6 - Adding an app is one small reviewed change (Priority: P2) — PR 2

**Goal**: one entry adds one private, cleaned-up repository; removing one is guarded.

**Independent Test**: quickstart proofs 15 and 16.

- [X] T031 [P] [US6] Add a mocked run to `modules/registry/tests/registry.tftest.hcl` with two apps: two repositories, both private, identical except name and tags
- [X] T032 [P] [US6] Add runbook entry `registry-app-add` to `docs/runbook.md`: one entry in `stacks/prod/registry.tf`, applied before fabrica's first push; removing an app needs servers moved off it first and the `allow-destroy` label

---

## Phase 9: User Story 7 - The owner is warned before storage costs money (Priority: P2) — PR 2

**Goal**: the daily run warns through `prod-alerts` at `data-model.md` Storage check.threshold.

**Independent Test**: offline test; quickstart proof 13.

- [X] T033 [US7] Write `scripts/registry-storage.sh` (sum per `data-model.md` Storage check.sum; at or above the threshold publish a WARNING to the topic named `prod-alerts` per `data-model.md` Storage check.route and exit 1; under it print totals and exit 0; API error exit 2) and `scripts/tests/registry-storage.test.sh` with a stub `oci` (under, at, above the threshold; missing size fails rather than passing); call it from `.github/workflows/registry-cleanup.yml`
- [X] T034 [P] [US7] Add runbook entry `registry-storage` to `docs/runbook.md` (severity WARNING; which part grew; prune versions with the owner's credential; ADR before 20 GiB; state stores excluded)

---

## Phase 10: User Story 8 - Both credentials can be rotated from written steps (Priority: P2) — PR 2

**Goal**: written rotation for both tokens, routine and after a leak.

**Independent Test**: quickstart proof 14.

- [X] T035 [P] [US8] Add runbook entry `registry-token-rotate` to `docs/runbook.md` from `specs/015-app-image-registry/contracts/rotation.md`, following `data-model.md` Token labels.state; add `REGISTRY_PUBLISH_TOKENS` and `REGISTRY_FETCH_TOKENS` ("never delete once set") and the `registry-cleanup` environment to `docs/github-settings.md`

---

## Phase 11: Polish and PR 2

- [X] T036 [P] Add runbook entry `registry-unreachable` to `docs/runbook.md` (running containers unaffected; fetches fail; Oracle status; nothing to change in terra)
- [X] T037 [P] Update `README.md`, `CLAUDE.md` (Current state: spec 015 in code, owner steps, linked pons brief 7 and fabrica build step 3) and the registry section of `terra Infrastructure Repository Build Guide.md`
- [X] T038 Run `scripts/run-tests.sh`, every `scripts/tests/*.test.sh`, and `pre-commit run --all-files`; open PR 2 "Add a private image registry for fabrica's apps, starting with pons-test (no spend)", stating 0 USD, the expected counts (1 to add) and the clean-up schedule Done 2026-12-15: CI pre-commit and `scripts/run-tests.sh` passed (29 suites, 19 script tests); PR 2 was #94.
- [X] T039 (owner) Merge PR 2 and apply `prod`; run `registry-cleanup.yml` once with `dry_run=true`; record both runs in `docs/proofs/0015-app-image-registry.md` Done 2026-12-15: prod apply run 49641322028 (1/0/0); dry run 49645031975; both in the proof record.

---

## Phase 12: Proofs (PR 3)

- [X] T040 (owner) Copy the `registry-publish` secret into fabrica's release environment as `contracts/fabrica-publishing.md` says Done 2026-12-15: fabrica `release` environment; holds token 2 since run 49657621272 (#99).
- [ ] T041 (owner) Run `scripts/registry-proof.sh` and `scripts/scope-proof.sh` for `pons`, `pons-uat-dev` and the server identities; record proofs 1–11 and V2, V3, V8 in `docs/proofs/0015-app-image-registry.md`; if V3 fails, stop and put FR-007 to the owner (plan.md Complexity Tracking)
- [ ] T042 (owner) Run proof 12 (clean-up keeps in-use) and proof 13 (warning with `warn_gib=0`); record V4, V6, V7
- [ ] T043 (owner) Rotate each token once by `registry-token-rotate` (proof 14), then `SECRET_STAGE=PREVIOUS scripts/registry-proof.sh`
- [ ] T044 (owner) Read the plans of throwaway branches for proofs 15 and 16 and discard them; check the cost report the next day (V1); delete the `proof-*` versions
- [ ] T045 Open PR 3 "Record the image registry proofs (no live change)" with `docs/proofs/0015-app-image-registry.md` and any spec or plan correction the V items required

---

## Dependencies

- Phase 1 → Phase 2 → Phase 3 (PR 1) → owner apply T016 → Phases 4–11 (PR 2) → T039 → Phase 12 (PR 3).
- T012 waits for T003 (public key) and T004 (owner approval); Phase 7 waits for T004.
- Within PR 2: Phase 4 (repository) before Phases 5, 6, 8; T029 before T033's workflow step; Phases 5–10 otherwise independent.
- US3 is built in PR 1 because every other story uses its credentials.

## Parallel examples

- PR 1: T005, T007, T009 together; then T010, T011, T014 together.
- PR 2: after T019, run T021, T022, T024, T026, T031, T032, T034, T035, T036 together; T027 → T028 → T029 in order.

## Implementation strategy

- **MVP**: PR 1 plus Phases 4–6 of PR 2: private repository, both credentials, publish and fetch proved. That unblocks pons brief 7 and fabrica's build step 3.
- The clean-up (US5) and warning (US7) ship in the same PR as the repository (constitution X); with only the test image they have nothing to remove yet, so they are proved with `proof-*` versions.
- Stop points: T004 (owner refuses the clean-up workflow) and T041 (V3 fails) both return to the owner before anything further merges.

## Phase 13: Convergence

- [X] T046 Make the publishing login work: Oracle refuses `docker login` with the `registry-publish` token (identical username form and read statement to `pons-registry-fetch`, which logs in); after the 30-minute no-attempt retry, if still refused, rotate per runbook `registry-token-rotate` (`REGISTRY_PUBLISH_TOKENS` = `["1","2"]`, bootstrap apply with owner approval), prove the new token with `docker login`, and replace `REGISTRY_TOKEN` in fabrica's `release` environment per FR-007 / SC-001 (contradicts)
- [X] T047 Correct research R3's note in `specs/015-app-image-registry/research.md`: splitting the publisher policy (#97) did not fix the login, so the stated cause is unproved; record the real cause once T046 finds it per FR-007 (partial)
- [X] T048 Name fabrica's `release` environment (`main` only), its secrets `REGISTRY_TOKEN` and `REGISTRY_USERNAME` and its variables `REGISTRY` and `REGISTRY_PREFIX` in `docs/fabrica/image-registry.md`, `specs/015-app-image-registry/contracts/fabrica-publishing.md` and `docs/github-settings.md`, and the rotation step that replaces `REGISTRY_TOKEN` in runbook `registry-token-rotate`, per FR-016 / FR-021 (partial)
- [X] T049 Record in `docs/proofs/0015-app-image-registry.md` the applies of #95 (run 49643370404, failed: API key before capability), #96 (run 49644554356, 1/0/0) and #97 (run 49649593760, 0/1/0), the `dry_run=true` clean-up run 49645031975 (0.00 GiB, no deletion), V2 (`<namespace>/<user>` works for the fetch login) and V8's token endpoint path (confirmed by the registry's `WWW-Authenticate` realm), and note the `modules/ci-identity` API-key ordering fix (#96) as work outside the spec, per FR-024 (partial)
- [X] T050 Update the spec 015 paragraph in `CLAUDE.md`: the `registry-cleanup` key and GitHub environment are done (#95, #96), fabrica's `release` environment holds the publishing login, and the open item is the refused publishing login (T046), per plan: owner steps (partial)

## Phase 14: Convergence

- [X] T051 Tick T003, T016, T038, T039 and T040 in `specs/015-app-image-registry/tasks.md`, each with where it was done (T003/T016: #95, #96 and the `registry-cleanup` environment; T038: CI pre-commit and `scripts/run-tests.sh` on PR #94; T039: runs 49641322028 and 49645031975; T040: fabrica `release` holds token 2, #99) per tasks: T003, T016, T038, T039, T040 (partial) Done 2026-12-15.
