---

description: "Task list for spec 010, the stopped-by-default dev server"
---

# Tasks: Stopped-by-default dev server for coding tools and agents

**Input**: Design documents from `specs/010-dev-server/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Requested by the spec (FR-019 plan-only tests, FR-020 proofs). Test tasks come before
the implementation they cover and must fail first.

**Organization**: by user story, grouped into the three PRs of research R13. PR 1 (bootstrap) and
PR 2 (global) are foundational; PR 3 (dev) carries every user story. Owner steps are marked
`(owner)`: they apply, dispatch or prove against real resources, and an agent never runs them.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: the user story from spec.md (US1–US8)

---

## Phase 1: Setup (Shared Infrastructure)

- [X] T001 Create branch `010-dev-server-1-bootstrap` from `main` for PR 1 (later PRs branch from `main` after the previous one merges: `010-dev-server-2-global`, `010-dev-server-3-dev`)
- [ ] T002 Confirm with the pons `dev` role which local port the coding interface listens on (research R5 verify); record it in `specs/010-dev-server/research.md` R5 and, if it is not 3773, update `specs/010-dev-server/data-model.md` Servers list.routes

---

## Phase 2a: Foundational — PR 1, bootstrap (research R3, R12, R13)

**Purpose**: the rights dev needs before its stack exists. Applied before PR 3.

- [X] T003 [P] Write failing assertions in `bootstrap/tests/invariants.tftest.hcl`: `dev-operator` has `read alarms in compartment ai:dev` and the alarm-suppression grant in `ai:dev` only; it still has no `manage instances`, no right outside `ai:dev`, no secret or object right; `pons` reads `pons-access-ci` in `ai:dev` and no other dev secret (data-model.md Rights)
- [X] T004 Find the IAM grant for creating and deleting alarm suppressions (research R3 verify a) in Oracle's Monitoring policy reference; record the statement and source in `specs/010-dev-server/research.md` R3. If only `manage alarms` works, record the wider right in `specs/010-dev-server/plan.md` Complexity Tracking
- [X] T005 Add the `dev-operator` statements (T004) and the `pons` dev statement in `bootstrap/identities.tf` (data-model.md Rights.dev-operator, Rights.pons); make T003 pass with `scripts/run-tests.sh`
- [X] T006 [P] Add `dev-operator` cases to `scripts/scope-proof.sh` (research R10): alarm read and suppression create/delete on a dev alarm allowed; instance update and terminate, secret read, state bucket read, prod instance list and prod alarm suppression refused
- [X] T007 [P] Update the rights table in `specs/001-bootstrap-change-pipeline/research.md` and FR-014 wording in `specs/001-bootstrap-change-pipeline/spec.md` (amended by spec 010: start/stop plus the down-alarm suppression), and `bootstrap/README.md` if it lists the rights
- [X] T008 Run `pre-commit run --all-files` and `scripts/run-tests.sh`; open PR 1 "Let the dev operator silence the dev down alarm and pons reach ssh-dev (no spend)" with the plan and cost 0 USD
- [X] T009 (owner) Merge PR 1, apply bootstrap (`apply.yml`, root `bootstrap`, the PR's counts), then run `scope-proof.yml` for `dev-operator`; record in `docs/proofs/0010-dev-server.md` (quickstart step 1)

---

## Phase 2b: Foundational — PR 2, global (research R6)

- [X] T010 Write a failing case in `stacks/global/tests/global.tftest.hcl`: the record guard accepts `ssh-dev` and `code` as owned by `dev:tunnel` and still rejects an unknown name
- [X] T011 Add `ssh-dev` and `code` to `records_owned_elsewhere` in `stacks/global/domain_appliedintelligent_com.tf`, owner `dev:tunnel`; make T010 pass
- [X] T012 Run the checks; open PR 2 "Let the dev stack own ssh-dev and code hostnames (no live change)"
- [X] T013 (owner) Merge PR 2 and apply global; `drift.yml` for global stays clean (quickstart step 2)

---

## Phase 2c: Foundational — PR 3 skeleton (`stacks/dev`)

**Purpose**: the root every user story fills in. Branch `010-dev-server-3-dev`.

- [X] T014 Create `stacks/dev/backend.tf` (oci backend, bucket `terraform-state`, key `stacks/dev/terraform.tfstate`, partial config), `stacks/dev/versions.tf` (as `stacks/prod/versions.tf` without `betteruptime`) and `stacks/dev/providers.tf` (OCI and Cloudflare, as prod) per contracts/stacks-and-modules.md
- [X] T015 [P] Create `stacks/dev/variables.tf`: `tenancy_ocid`, `region`, `oci_profile`, `cloudflare_account_id`, `alert_email` (sensitive), `ssh_public_keys` (optional), `availability_domain_offset`, typed, described and validated as in `stacks/prod/variables.tf`; copy the owner's public keys to `stacks/dev/keys/`
- [X] T016 [P] Create `stacks/dev/servers.tf` with `var.servers` (data-model.md Servers list.key, .ocpus, .memory_gb, .boot_gb, .subnet, .routes) and its validations, modelled on `stacks/uat/servers.tf`; the cost-cap totals narrow the canonical per-entry limits to 1 core, 6 GB, 50 GB (research R8)
- [X] T017 Create `stacks/dev/main.tf` locals (`tags = { env = "dev", stack = "dev" }`, compartment, zone id, ssh keys, availability domains, `vault`) and data sources: compartments `ai` and `ai/dev` by name with postconditions, dev vault and secrets key by name, availability domains, objectstorage namespace, `terraform_remote_state.global` (zone ids only), as `stacks/prod/main.tf`
- [X] T018 Create `stacks/dev/tests/dev.tftest.hcl` with mock providers and overrides for the data sources (copy the pattern from `stacks/uat/tests/uat.tftest.hcl` and `stacks/prod/tests/`), and one passing run that plans the default `servers`
- [X] T019 Add `stacks/dev` to `.github/workflows/lock-providers.yml` and generate `stacks/dev/.terraform.lock.hcl` for linux_arm64 and linux_amd64 (`terraform providers lock -platform=linux_arm64 -platform=linux_amd64`)
- [X] T020 Add `module "network"` to `stacks/dev/main.tf` (env `dev`, cidr `10.30.0.0/16`, `subnets = { dev = { cidr = "10.30.1.0/24" } }`, `bastion_subnet_key = "dev"`, `bastion_client_cidrs = ["192.0.2.1/32"]`, tags), as `stacks/uat/main.tf` (research R7)
- [X] T021 Add `module "alerts"` to `stacks/dev/main.tf` (`modules/alert-topic`, name `dev-alerts`, compartment, owner email, tags)

**Checkpoint**: `terraform -chdir=stacks/dev validate` passes; user stories can start.

---

## Phase 3: User Story 1 — The owner starts dev, codes through Access, and stops it (P1) 🎯 MVP

**Goal**: a server, its tunnel with `ssh-dev` and `code` behind Access, and start/stop buttons.

**Independent Test**: quickstart steps 4, 5 and 8: press start, reach both hostnames after a login,
refused without one; press stop.

### Tests for User Story 1

- [X] T022 [P] [US1] Add failing runs to `stacks/dev/tests/dev.tftest.hcl`: one instance `dev-dev` from `module.server["dev"]`; the tunnel's routes are `ssh-dev` → `ssh://localhost:22` with `people-and-ci` and `code` → the Servers list.routes service with `people` (data-model.md Servers list.routes); the access module runs with `env = "dev"`; the `vault` input of `module.access` and `module.tunnel` is the dev vault and the `ai/dev` compartment, so `server-dev-tunnel-token` and `pons-access-ci` are written only there (FR-019)
- [X] T023 [P] [US1] Create `scripts/tests/dev-power.test.sh` (a stub `oci` on `PATH` that records calls and returns scripted states), with failing table cases from contracts/dev-power.md: start from STOPPED (suppressions replaced by a 15-minute one, then START, wait RUNNING); start when RUNNING (no call but reads, exit 0); stop from RUNNING (suppression first, then SOFTSTOP); stop when STOPPED (ensures a standing suppression, exit 0); STARTING/STOPPING settle first; zero or two instances (exit 2); missing alarm (exit 2); out-of-capacity on START (exit 3); failed action (exit 1)

### Implementation for User Story 1

- [X] T024 [US1] In `stacks/dev/main.tf`, add `module "access"` (`env = "dev"`, owner email, dev vault, tags) and `module "tunnel"` (`for_each = var.servers`, routes = each entry's routes plus `ssh-<role>` with `people-and-ci`, `alert_on_down = false`, dev vault), as prod (research R5)
- [X] T025 [US1] In `stacks/dev/main.tf`, add `module "server"` (`for_each = var.servers`, env `dev`, `nsg_ids = [module.network.nsg_ids["internal"]]`, `token_secret_id = module.tunnel[each.key].token_secret_id`, `alarm_topic_id = module.alerts.topic_id`) with no `state` argument (research R1)
- [X] T026 [US1] Write `scripts/dev-power.sh start|stop` per contracts/dev-power.md (OCI CLI; names resolved, never OCIDs; `set -euo pipefail`; no secret printed); make T023 pass (built: the compartment is the `DEV_COMPARTMENT_ID` variable on the `dev-operator` environment, because `dev-operator` cannot list compartments; contracts/dev-power.md updated)
- [X] T027 [US1] Write `.github/workflows/dev.yml` per contracts/dev-power.md: `workflow_dispatch` input `action` (start, stop), environment `dev-operator`, `concurrency: tfstate-dev` without cancel, `contents: read`, OCI config via `scripts/ci-oci-config.sh`, then `scripts/dev-power.sh "$ACTION"` with `GITHUB_RUN_URL`, and a job summary listing the state and, after start, both hostnames

**Checkpoint**: tests T022, T023 pass; dev can be started and stopped once applied.

---

## Phase 4: User Story 2 — dev can never reach prod (P1)

**Goal**: dev's own unpeered network; server identity limited to the dev vault.

**Independent Test**: quickstart step 6.

### Tests for User Story 2

- [X] T028 [P] [US2] Add failing runs to `stacks/dev/tests/dev.tftest.hcl`: VCN `10.30.0.0/16`; one subnet `10.30.1.0/24`; a NAT gateway and a service gateway exist; no internet gateway, DRG, DRG attachment, LPG or remote peering resource in the plan; `assign_public_ip = "false"` and `are_legacy_imds_endpoints_disabled = true` on the instance; the server is in `internal` only, never `db-client`; the only `terraform_remote_state` is global's

### Implementation for User Story 2

- [X] T029 [US2] Make T028 pass; adjust `module "network"` from T020 in `stacks/dev/main.tf` if a guard fails

**Checkpoint**: isolation guards hold in tests.

---

## Phase 5: User Story 3 — dev is stopped every night (P1)

**Goal**: a 22:00 UTC stop that succeeds whether dev runs or not.

**Independent Test**: quickstart step 10.

- [X] T030 [US3] Add `schedule: - cron: "0 22 * * *"` to `.github/workflows/dev.yml`, mapping a scheduled run to `stop` (`ACTION: ${{ inputs.action || 'stop' }}`), with a comment naming clarification Q1 and runbook `dev-power-failed`
- [X] T031 [P] [US3] Add a case to `scripts/tests/dev-power.test.sh`: a scheduled stop with dev already stopped and its suppression present makes no write call and exits 0

---

## Phase 6: User Story 4 — Running state is never drift; changes only through CI (P1)

**Goal**: plans ignore running state; dev in apply, plan and drift; first creation ends stopped.

**Independent Test**: quickstart steps 4 and 5 (empty plans stopped and running) and the drift run.

### Tests for User Story 4

- [X] T032 [P] [US4] Add failing runs to `stacks/dev/tests/dev.tftest.hcl`: with the instance mocked as `STOPPED` and as `RUNNING` in state, a plan makes no change to it; the configuration never sets `state` (assert the planned `state` equals the mocked one) (built: a mocked plan cannot see the instance's `state` without changing the server module, so `scripts/tests/dev-root.test.sh` checks it statically; a scratch copy with `state` set fails it)
- [X] T033 [P] [US4] Add a test `scripts/tests/dev-first-boot.test.sh` (stub `curl` and `oci`): tunnel healthy at the 2nd poll → stop runs, exit 0; never healthy in the time limit → stop still runs, exit 1 naming runbook `tunnel-down`; a replacement plan (`["delete","create"]` or `["create","delete"]`) → stop runs; plan without a dev instance create → nothing runs

### Implementation for User Story 4

- [X] T034 [US4] Write `scripts/dev-first-boot.sh <saved-plan-json>` (research R2): if the plan's `resource_changes` for `module.server["dev"].oci_core_instance.this` has `create` among its actions (create or replace), poll the dev tunnel's status through the Cloudflare API (tunnel found by name `dev-dev`, account from `CLOUDFLARE_ACCOUNT_ID`) every 30 s for up to 20 minutes, then run `scripts/dev-power.sh stop`; make T033 pass (built: `scripts/dev-first-boot.sh <actions> <tunnel id>`; apply.yml extracts only the action list, never writing the plan's JSON, and passes the `tunnel_ids` output)
- [X] T035 [US4] In `.github/workflows/apply.yml`: add `dev` to the `root` options; extend the capacity retry branch to `stacks/dev`; after a successful dev apply run `scripts/dev-first-boot.sh` on the saved plan's JSON (contracts/dev-power.md)
- [X] T036 [P] [US4] In `.github/workflows/plan.yml`, make sure `stacks/dev` changes are planned with `everyday-plan` and concurrency `tfstate-dev` (check `scripts/changed-roots.sh` finds the new root; add it if roots are listed); leave the `allow-destroy` guard on prod and global only (built: no change needed; `scripts/changed-roots.sh` finds `stacks/dev`, and plan.yml already gives it `everyday-plan` and `tfstate-dev`)
- [X] T037 [P] [US4] In `.github/workflows/drift.yml`, set the matrix to `[global, prod, dev]` and update the comment (FR-014)

---

## Phase 7: User Story 5 — The start/stop credential can do nothing else (P1)

**Goal**: `dev.yml` holds only `dev-operator`, whose rights were narrowed in PR 1.

**Independent Test**: the scope proof run in T009 and again after dev exists (T051).

- [X] T038 [US5] Check `.github/workflows/dev.yml` references only the `dev-operator` environment's secrets and no repository secret; add a comment stating FR-011; add a check in `scripts/tests/dev-power.test.sh` (or a small grep test beside it) that `dev.yml` names no environment other than `dev-operator`

---

## Phase 8: User Story 6 — Alarms are quiet when dev is stopped on purpose (P2)

**Goal**: module alarms on `dev-alerts`; suppression on deliberate stops; no tunnel down alert.

**Independent Test**: quickstart steps 4, 8 and 9.

### Tests for User Story 6

- [X] T039 [P] [US6] Add failing runs to `stacks/dev/tests/dev.tftest.hcl`: three alarms `dev-dev-down`, `dev-dev-cpu`, `dev-dev-memory`, each with a severity and a runbook link, destination the `dev-alerts` topic; topic named `dev-alerts`; the tunnel's down alert is absent (`alert_on_down = false`)

### Implementation for User Story 6

- [X] T040 [US6] Make T039 pass; adjust `module "alerts"` from T021 in `stacks/dev/main.tf` if needed
- [X] T041 [P] [US6] Add runbook entries in `docs/runbook.md`: `dev-power` (buttons, 22:00 UTC stop, suppressions, restarting after the nightly stop), `dev-power-failed` (failed start/stop/nightly run, capacity, scheduled workflows disabled after 60 days), and a dev note under `server-down` (a `dev-dev-down` email means dev stopped without the button; press stop to restore the suppression)

---

## Phase 9: User Story 7 — pons configures dev through Access (P2)

**Goal**: handover outputs, and pons's right from PR 1.

**Independent Test**: quickstart step 7.

- [X] T042 [P] [US7] Add failing runs to `stacks/dev/tests/dev.tftest.hcl` for the outputs (data-model.md Outputs): present and carrying no credential; `access_ci_secret_id` and `tunnel_token_secret_ids` are OCIDs, not secret values
- [X] T043 [US7] Write `stacks/dev/outputs.tf` with the outputs of data-model.md Outputs (`server_private_ips`, `inventory_tags`, `ssh_hostnames`, `code_hostname`, `tunnel_token_secret_ids`, `access_ci_secret_id`, `alert_topic_id`); make T042 pass

---

## Phase 10: User Story 8 — Tests prove isolation and quiet state without touching the cloud (P1)

**Goal**: the guards of FR-019 fail on a bad change.

**Independent Test**: on a scratch branch, each mutation listed in quickstart "Offline" makes a test
fail; revert.

- [X] T044 [US8] Add failing `expect_failures` runs to `stacks/dev/tests/dev.tftest.hcl` for `var.servers` (data-model.md Servers list.key, .ocpus, .memory_gb, .boot_gb, .subnet): a second entry, a key other than `dev`, 2 cores, 7 GB, 51 GB total, subnet `app`
- [X] T045 [US8] Run `scripts/run-tests.sh` and every `scripts/tests/*.test.sh`; then on a scratch copy try the quickstart "Offline" mutations (prod range, public IP, `state` set, second server, `code` as `people-and-ci`) and confirm each fails a test; note the result in the PR description (done 2026-12-10: 26 Terraform suites and 11 script tests pass; prod range, public IP, second server and `code` as people-and-ci fail dev.tftest.hcl; `state` set and `alert_on_down = true` fail dev-root)

---

## Phase 11: Polish, PR 3 and proofs

- [X] T046 [P] Generate `stacks/dev/README.md` with terraform-docs and add a short "Start and stop" section pointing to `dev.yml` and runbook `dev-power`
- [X] T047 [P] Update `terra Infrastructure Repository Build Guide.md` (dev row: 50 GB, own NAT gateway, 0 USD, stopped by default, buttons and 22:00 UTC stop; build order item 9) and the "Current state" of `CLAUDE.md` for spec 010
- [X] T048 Create `docs/proofs/0010-dev-server.md` with one section per quickstart step (result, date, run link) and the research verify list (R1, R3 a–c, R5 port)
- [ ] T049 Run `pre-commit run --all-files`; open PR 3 "Add the dev server (1 OCPU, 6 GB), stopped by default (no spend)" stating cost 0 USD, that no uat run is needed (no server-level path changed), the dev plan counts, and the linked pons work (`dev` role on the agreed port)
- [ ] T050 (owner) Merge PR 3; apply dev (`apply.yml`, root `dev`, the PR's counts) and check quickstart step 4: created, tunnel healthy, stopped by the job, suppression present, empty plan
- [ ] T051 (owner) Run quickstart steps 5–10 (start, Access, empty plan running, isolation, pons, stop, real failure alarm, nightly stop) and `scope-proof.yml` for `dev-operator`; record in `docs/proofs/0010-dev-server.md`, including the R3 verify outcomes. If R1 or R3 fails, open the fallback as its own PR with a uat run
- [ ] T052 (owner) At month end, check the invoice shows no dev charge (quickstart step 11, SC-007) and record it

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (T001–T002) → PR 1 (T003–T009) → PR 2 (T010–T013) → PR 3 skeleton (T014–T021) → user
  stories → Polish.
- PR 3 is opened only after T009 and T013 are applied: the dev plan reads the bootstrap rights and
  global's acceptance of the hostnames.

### Story dependency graph

```text
US2 (network) ─┐
US6 (alerts) ──┼─► US1 (server, tunnel, access, buttons) ─► US3 (nightly) ─► US4 (CI, first stop)
               │                                         └─► US5 (credential check)
               └─► US7 (outputs)            US8 (guard tests) after US1, US2, US6
```

### Within each story

Tests first and failing, then implementation, then the checkpoint.

## Parallel Examples

- PR 1: T003, T006 and T007 in parallel; T005 after T004.
- PR 3: T015 and T016 together; then T022, T023, T028, T032, T033, T039, T042 (all tests, different
  run blocks or files) together; T036, T037, T041, T046, T047 together.

## Implementation Strategy

### MVP

PR 1, PR 2, then PR 3 with US2 + US6 + US1: a server in its own network, reachable through Access,
with start and stop buttons. The nightly stop (US3) and the CI first-stop (US4) complete the
stopped-by-default promise and ship in the same PR, because dev must not be applied without them.

### Incremental delivery

Each PR is applied and proved before the next is opened. Fallbacks from research R1/R3 are separate
PRs with a uat run.

### Notes

- Never run `apply`, `destroy` or a real-backend `import` without the owner's go-ahead for that
  specific change; agents stop at the `(owner)` tasks.
- Never read `*.tfvars`, state, `.env*` or keys.
