---

description: "Task list for spec 011, separate pons credentials"
---

# Tasks: Separate pons credentials for production and for test and development

**Input**: Design documents from `specs/011-split-pons-credentials/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Requested by the spec (FR-009 to FR-011). Test tasks come before the implementation they
cover and must fail first.

**Organization**: by user story, in the order of the two pull requests of research R9. PR 1 (bootstrap)
carries US1, US2 and US4; PR 2 (login keys) carries US3 and US5. Steps marked `(owner)` use real keys or
real resources; an agent never runs them. Every apply and uat run needs the owner's go-ahead.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: the user story from spec.md (US1–US5)

---

## Phase 1: Setup

- [X] T001 Create branch `011-split-pons-credentials-1-bootstrap` from `main`, carrying `specs/011-split-pons-credentials/`; leave the owner's uncommitted edits in `terra Infrastructure Repository Build Guide.md` unstaged
- [X] T002 (owner) Make both key pairs on the laptop, outside the repository (quickstart step 1), and place the public half at `bootstrap/keys/pons-uat-dev-<yyyymm>.pub.pem` (data-model.md Credential sets.Registered public key)
- [X] T003 [P] Create `docs/proofs/0011-split-pons-credentials.md` with empty result tables for quickstart steps 3 to 8, including the open rows for the dev key swap (FR-013) and the key placement
- [ ] T004 (owner) Record the login keys `app` and `workers` accept today (`ssh-keygen -lf ~/.ssh/authorized_keys`, fingerprints only) in `docs/proofs/0011-split-pons-credentials.md`, as the "before" of US4 scenario 4

---

## Phase 2: Foundational (blocks US1, US2 and US4)

- [X] T005 In `bootstrap/identities.tf`, build the inventory statements (`read instance-family`, `read virtual-network-family`) from one local keyed by environment, and make the `pons` entry use it for all three environments; `scripts/run-tests.sh` still passes, proving the rights are unchanged (research R2)
- [X] T006 In `scripts/scope-proof.sh`, add `denied_existing` (same command as `PROOF_OWNER_PROFILE` must succeed, then the tested identity must get an authorisation error; output discarded), one shared list of the 7 production secrets replacing the list in `pons_keys_denied`, and an exit 2 when an id or profile needed by a pons identity is missing (contracts/scope-proof.md)

**Checkpoint**: no right has changed; the pieces both identities need exist.

---

## Phase 3: User Story 1 - Unmerged code cannot reach production (Priority: P1) 🎯 MVP

**Goal**: a second identity exists that production refuses completely.

**Independent Test**: `scripts/scope-proof.sh pons-uat-dev` shows every production case refused.

### Tests for User Story 1

- [X] T007 [US1] In `bootstrap/tests/invariants.tftest.hcl`, add a failing run: no `pons-uat-dev` statement contains `ai:prod` or `compartment terraform`, each starts with `read` or `inspect`, the only tenancy-wide one is `inspect compartments`, and the identity has at least one API key (research R5)
- [X] T008 [P] [US1] Write `scripts/tests/scope-proof-pons.test.sh` with a stub `oci`, for `pons-uat-dev`: passes on designed behaviour; fails when a production read is allowed, when the owner cannot read the target, and on a non-authorisation error; exits 2 on a missing id; no secret value in the output; the script's secret list equals the default of `pons_secret_names` in `bootstrap/variables.tf` (research R6)

### Implementation for User Story 1

- [X] T009 [US1] Add `pons-uat-dev` to `local.identities` in `bootstrap/identities.tf` with the statements of data-model.md Policy statements.pons-uat-dev, and its holder to `key_consumers` in `bootstrap/outputs.tf` (data-model.md Credential sets.Private halves held in, Outputs.key_inventory); T007 passes
- [X] T010 [US1] Add the `pons-uat-dev` case to `scripts/scope-proof.sh` with every refused row of contracts/scope-proof.md, including the same-name update of `dev-dev`; update the usage comment and the header's "No case writes on purpose" to name that harmless attempt; T008 passes

**Checkpoint**: the plan adds one identity that cannot reach production.

---

## Phase 4: User Story 2 - pons can work on test and development with the new set (Priority: P1)

**Goal**: the second identity lists uat and dev servers and reads one access token in each.

**Independent Test**: the allowed rows of `scripts/scope-proof.sh pons-uat-dev` pass, and other secrets there are refused.

- [X] T011 [US2] In `bootstrap/tests/invariants.tftest.hcl`, assert the statement set of `pons-uat-dev` equals data-model.md Policy statements.pons-uat-dev exactly (7 statements)
- [X] T012 [US2] Extend `scripts/tests/scope-proof-pons.test.sh` (allowed rows fail when the stub refuses them, including an instance with no tags or no private address), then add the allowed rows of contracts/scope-proof.md, with `dev-dev`'s tags and private address (FR-003), to the `pons-uat-dev` case in `scripts/scope-proof.sh`

**Checkpoint**: US1 and US2 are complete in code.

---

## Phase 5: User Story 4 - Production is unchanged, and the production set works there only (Priority: P1)

**Goal**: `pons` keeps its production rights and loses uat and dev.

**Independent Test**: `scripts/scope-proof.sh pons` shows all 7 production secrets and the production inventory allowed, and uat and dev refused.

### Tests for User Story 4

- [X] T013 [US4] In `bootstrap/tests/invariants.tftest.hcl`, replace the runs `pons_reads_only_the_uat_ci_token_in_uat` and `pons_reads_only_the_dev_ci_token_in_dev` with a failing one: the statement set of `pons` equals data-model.md Policy statements.pons exactly and none names `ai:uat` or `ai:dev`
- [X] T014 [US4] Extend `scripts/tests/scope-proof-pons.test.sh` with the `pons` column of contracts/scope-proof.md (fails until T016)

### Implementation for User Story 4

- [X] T015 [US4] Narrow `pons` in `bootstrap/identities.tf` to `["prod"]`, remove its two uat and dev secret statements, say "production" in its description, and name its three pons environments in `key_consumers` in `bootstrap/outputs.tf`; T013 passes
- [X] T016 [US4] Rewrite the `pons` case in `scripts/scope-proof.sh` to contracts/scope-proof.md, dropping the read of the non-existent `server-proof-not-granted`; T014 passes
- [X] T017 [P] [US4] Amend the single-identity statements (FR-014), marked "amended by spec 011": `specs/001-bootstrap-change-pipeline/{spec,research,data-model}.md` and `contracts/vault-secrets.md` there, `specs/005-uat-environment/{spec,research,data-model}.md`, `specs/010-dev-server/{spec,research,data-model}.md`, and `contracts/stacks-and-modules.md` in both
- [X] T018 [P] [US4] Update `bootstrap/README.md` (identity list under "Keys"; who reaches `ai/uat` and `ai/dev`) and the cloud-key row of the rotation table in `README.md`: one line per pons identity with its holder (research R8)

### Delivery of PR 1

- [ ] T019 [US4] Run `pre-commit run --all-files` and `scripts/run-tests.sh`; open PR 1 "Give pons a separate identity for uat and dev, and keep the existing one to prod (no spend)" with cost 0 USD and the rollback of research R3; check the `bootstrap` plan comment shows 6 to add, 3 to change, 0 to destroy, and stop if it does not
- [ ] T020 [US4] (owner) Merge PR 1 and apply root `bootstrap` with those counts; record the run in `docs/proofs/0011-split-pons-credentials.md` (quickstart step 3)
- [ ] T021 [US4] (owner) Run the identity proof for `pons` and `pons-uat-dev` and `scope-proof.yml`; paste the tables into `docs/proofs/0011-split-pons-credentials.md` (quickstart step 4; SC-001 to SC-003)

**Checkpoint**: the cloud identities are split and proved. No server has changed.

---

## Phase 6: User Story 3 - A new test server accepts only the right keys (Priority: P1)

**Goal**: new uat and dev servers take the owner's key and the new key, not `pons-ci`.

**Independent Test**: on a uat server made from the PR branch, the new key and the owner's log in and `pons-ci` is refused.

- [ ] T022 [US3] After PR 1 is applied, create branch `011-split-pons-credentials-2-login-keys` from `main` and write the failing `scripts/tests/login-keys.test.sh`: key material per folder as in data-model.md Login keys accepted, only public keys present, the two pons keys differ, and no file in `.github/workflows/` sets `ssh_public_keys`; include a self-check that each mistake is caught (research R5)
- [ ] T023 [US3] (owner) Place `pons-ci-uat-dev.pub` in `stacks/uat/keys/` and `stacks/dev/keys/` (data-model.md Credential sets.Login key, public half)
- [ ] T024 [US3] Remove `stacks/uat/keys/pons-ci.pub` and `stacks/dev/keys/pons-ci.pub`; leave `stacks/prod/keys/` untouched; T022 passes

**Checkpoint**: key files are right; the live proof follows in Phase 8, once PR 2 is complete.

---

## Phase 7: User Story 5 - Either set can be rotated without touching the other (Priority: P2)

**Goal**: written steps for all four keys.

**Independent Test**: for each key a reader finds where the private half goes, how running servers get it, and how to check the old one is refused.

- [ ] T025 [P] [US5] Add `login-key-rotate` to `docs/runbook.md` for `pons-ci` and `pons-ci-uat-dev`: make the pair, change the `.pub` in the right `stacks/*/keys/`, pons adds the new key on running servers and proves it before removing the old, the refusal check with the SSH options of research R7, and that the other set is not involved
- [ ] T026 [P] [US5] Add the login-key row to the rotation table in `README.md`, linking to `docs/runbook.md#login-key-rotate`
- [ ] T027 [P] [US5] Publish `specs/011-split-pons-credentials/contracts/pons-credentials.md` as `docs/pons/credentials.md`, and state in `docs/pons/dev-role.md` which identity and login key reach dev that the swap there is pons's (FR-013), and that no git credential on dev may push, replacing its current git credentials line (FR-015)

---

## Phase 8: Delivery of PR 2 and live proof

- [ ] T028 [P] Update `CLAUDE.md` "Current state" with spec 011 and its open owner and pons steps
- [ ] T029 [P] Update the pons identity row, the access-token text and the specs table in `terra Infrastructure Repository Build Guide.md`, and ship it in PR 2. The owner's pending edits to that file go first, in their own pull request; ask the owner before committing them
- [ ] T030 Run `pre-commit run --all-files` and `scripts/run-tests.sh`; open PR 2 "Give uat and dev their own pons login key (no spend)" with cost 0 USD and the server-level box; check the `dev` plan shows no changes, and stop if it does not
- [ ] T031 [US3] (owner) Run `uat` create from the PR 2 branch, do the three login checks, run `uat` destroy; record in `docs/proofs/0011-split-pons-credentials.md` (quickstart step 5; SC-004)
- [ ] T032 (owner) Merge PR 2 with `checks` and `uat-tested` green; start `drift.yml` from `main` and record that prod and dev are clean in `docs/proofs/0011-split-pons-credentials.md` (SC-006)
- [ ] T033 [US1] (owner) Prove `app` and `workers` refuse the new key and their login gates refuse the uat and dev tokens, and that their accepted keys equal T004; record in `docs/proofs/0011-split-pons-credentials.md` (quickstart step 6; SC-005)
- [ ] T034 Run the whole-repository key check and record it in `docs/proofs/0011-split-pons-credentials.md` (quickstart step 7; SC-007)
- [ ] T035 Open a PR committing the filled `docs/proofs/0011-split-pons-credentials.md`, with the dev key swap and the key placement left open
- [ ] T036 (owner, linked pons work) After pons swaps the key on the running dev server, record that `pons-ci-uat-dev` logs in on `ssh-dev` and `pons-ci` is refused, and close the row in `docs/proofs/0011-split-pons-credentials.md` (FR-013)
- [ ] T037 (owner, linked pons work) Once pons's GitHub environments exist, put the private halves there per `docs/pons/credentials.md`, delete the laptop copies and the two OCI profiles, and record it in `docs/proofs/0011-split-pons-credentials.md`

---

## Dependencies & Execution Order

- **T002** blocks T009: without the public key file the identity would have no key, and T007 fails.
- **T004** must be done before T033, whose comparison uses it.
- **Phase 2** blocks US1, US2 and US4. Those three edit the same files, so they run in order: US1 → US2 → US4. They ship together in PR 1.
- **T020** (apply) blocks T021 and all of PR 2: the uat login reads its access token with the new identity.
- **US3** and **US5** share PR 2 and touch different files; either can go first.
- **T031** needs the PR's final commit: a push after the uat run needs a new run.
- **T036** and **T037** wait on pons and block nothing else.

### Parallel examples

- Setup: T003 while the owner does T002.
- US1: T008 alongside T007.
- US4: T017 and T018, once T015 has settled the wording.
- PR 2: T025, T026, T027, T028 and T029 together.

---

## Implementation Strategy

**MVP**: PR 1 (Phases 1 to 5). US1 is the smallest story of value, but it ships with US2 and US4: an
identity that only proves refusals is of no use to pons, and the old one must lose uat and dev in the
same apply. After PR 1, pons can be given a cloud identity safe for branch code.

**Then** PR 2 completes the split with the login keys. Until it is merged, do not give pons's `uat`
environment any login key: the only one uat accepts is still production's.

**Done** when T035 is merged. T036 and T037 stay visible in the proof record until
pons's side is done.
