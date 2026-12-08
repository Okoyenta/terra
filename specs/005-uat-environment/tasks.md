---

description: "Task list for the throwaway uat environment"
---

# Tasks: Throwaway uat environment for testing server-level changes

**Input**: Design documents from `specs/005-uat-environment/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Included, because the spec requires them (US8, FR-016). Test tasks come first in each
story and must fail before their implementation exists:
- `terraform test` (plan only, mocks) for Terraform guarantees;
- bash table tests for the scripts.

**Organization**: grouped by user story. **Delivery is three PRs in a fixed order** (research
R14):

- **PR 1, bootstrap**: Phase 2a.
- **PR 2, global**: Phase 2b.
- **PR 3, uat**: Phases 1, 3–10 and 11.

PR 3 is merged only after PRs 1 and 2 are applied. Its real runs also need the NAT gateway limit
raised to 3 (T001).

**Agent rule**: tasks marked **(owner)** do one of the following, and only the owner does them:

- apply;
- press the uat button;
- change GitHub or OCI settings;
- record real proofs.

Applies to bootstrap and global go through `apply.yml` on `main` with the reviewed counts. Agents
run `plan`, tests and checks, never apply, and never read `*.tfvars`, state or keys (CLAUDE.md;
constitution Agent Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US8 from spec.md
- Paths are relative to the repository root

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: the account prerequisite, the uat root skeleton and its providers, so `init` and
`validate` pass.

- [ ] T001 (owner) Ask Oracle to raise the tenancy's NAT gateway limit to 3 in eu-frankfurt-1 (quickstart.md Prerequisites 1; research R4). Record the request date and the approval date in `docs/proofs/0005-uat-environment.md`.
- [X] T002 [P] Create `stacks/uat/` with the files below; follow `stacks/prod` for layout and header comments:
  - `backend.tf`: `backend "oci"` with bucket `terraform-state-uat` and key `stacks/uat/terraform.tfstate`, partial config only (contracts/stacks-and-modules.md `stacks/uat`).
  - `versions.tf`: `required_version = "~> 1.15.0"`, `oracle/oci ~> 9.15`, `hashicorp/time ~> 0.13`. No `cloudflare`, no `random`.
  - `providers.tf`: `provider "oci"` with `region` and `config_file_profile` from variables, as prod.
  - Empty `main.tf`, `servers.tf`, `variables.tf`, `outputs.tf`.
- [X] T003 Generate `stacks/uat/.terraform.lock.hcl` with `terraform -chdir=stacks/uat init -backend=false`, then `terraform -chdir=stacks/uat providers lock -platform=linux_arm64 -platform=linux_amd64`.
- [X] T004 [P] Copy the public SSH keys `stacks/prod/keys/*.pub` to `stacks/uat/keys/`. These are public halves only (research R5); if a uat-only pons key is preferred, the owner commits it instead. Depends on spec 004 T007 (the prod keys committed); stop and ask if `stacks/prod/keys/` holds no `.pub` file.
- [X] T005 [P] Make sure `scripts/run-tests.sh` picks up `stacks/uat/tests/` and `scripts/tests/*.test.sh`. Add a `scripts/tests` loop if it has none, and keep its credential-leak guard.

---

## Phase 2a: Foundational — PR 1, bootstrap (research R2, R3)

**Purpose**: the rights global needs to write into `ai/uat`, the narrowed uat credential, and
pons's uat secret.

**⚠️ CRITICAL**: global's PR 2 fails to apply without this. Apply it before PR 2 merges.

- [X] T006 Write tests first in `bootstrap/tests/invariants.tftest.hcl` (data-model.md "Rights"):
  - `terraform-ci` holds exactly the four `ai:uat` statements;
  - `terraform-ci-plan` holds `read vaults`, `read keys`, `read secrets` and `read ons-family` in `ai:uat`, and no `manage`, `use`, `secret-family` or `secret-bundles` there;
  - `terraform-uat` has no `all-resources` statement, and has each family statement from contracts/stacks-and-modules.md;
  - `terraform-uat` has no `secret-bundles`, `vaults`, `keys`, `manage secret-family` or `manage ons-family`;
  - pons has exactly one `ai:uat` statement, for `pons-access-ci`.
- [X] T007 Implement the statements in `bootstrap/identities.tf` per contracts/stacks-and-modules.md `bootstrap`:
  - add the `ai:uat` lines to `terraform-ci` and `terraform-ci-plan`;
  - replace `terraform-uat`'s `manage all-resources in compartment ai:uat` with the family list;
  - add pons's `read secret-bundles in compartment ai:uat where target.secret.name = 'pons-access-ci'`.
  Comment each block with its research reference. T006 passes.
- [X] T008 [P] Add the uat cases to `scripts/scope-proof.sh uat`. Each must be refused:
  - read a secret bundle in `ai:uat`;
  - schedule deletion of `uat-vault`;
  - list instances in `ai:prod`;
  - read an object in `terraform-state`.
  Also add one allowed case: list VCNs in `ai:uat`.
- [X] T009 [P] Add rows for `server-uat-tunnel-token` and `pons-access-ci` (`uat-vault`) to `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md`: writer global (spec 005); readers the uat server, and pons respectively.
- [X] T010 [P] Update `bootstrap/README.md` with the narrowed uat credential and the everyday credential's `ai:uat` rights.
- [X] T011 Run `pre-commit run --all-files` and `scripts/run-tests.sh`; open PR 1 "Narrow the uat credential and let global write uat's tunnel and Access secrets (no live resource)". State: cost 0 USD; no uat test needed (not server-level).
- [ ] T012 (owner) Merge PR 1, apply `bootstrap` through the identity pipeline with the reviewed counts, then run `scope-proof.yml`. Record the uat cases in `docs/proofs/0005-uat-environment.md`. Covers research verify items 2 and 3.

---

## Phase 2b: Foundational — PR 2, global (research R1, R11, R12)

**Purpose**: the permanent uat tunnel, `ssh-uat` with Access, the `uat-ci` token and the
`uat-alerts` topic, all from `main`.

**⚠️ CRITICAL**: the uat server cannot connect its tunnel, and its alarms have no destination,
until this is applied.

- [X] T013 Write tests first in `modules/tunnel/tests/` (contracts/stacks-and-modules.md `modules/tunnel`):
  - `alert_on_down` defaults to `true` and the down policy is enabled;
  - set to `false`, the policy exists with `enabled = false`.
- [X] T014 Add `variable "alert_on_down"` (bool, default `true`, description) to `modules/tunnel/variables.tf`. Set `enabled = var.alert_on_down` on `cloudflare_notification_policy.down` in `modules/tunnel/main.tf`. Regenerate `modules/tunnel/README.md` with terraform-docs. T013 passes, and `stacks/prod` tests still pass unchanged.
- [X] T015 Write tests first in `stacks/global/tests/global.tftest.hcl` (data-model.md "uat permanent"):
  - the uat tunnel has exactly one route `ssh-uat` → `ssh://localhost:22`, `people-and-ci`;
  - the Access application uses `uat-people` and `uat-ci`;
  - the down alert is disabled;
  - both secrets target the uat vault (mocked lookup);
  - `uat-alerts` is in `ai/uat`;
  - `ssh-uat` is in `records_owned_elsewhere`;
  - the tag marker says `env=uat stack=global`.
- [X] T016 Create `stacks/global/uat.tf` per contracts/stacks-and-modules.md `stacks/global`:
  - lookups by name, each with a postcondition: `ai/uat` compartment, `uat-vault` (ACTIVE), `uat-secrets-key`;
  - `module "uat_access"` (`modules/access`, `env = "uat"`);
  - `module "uat_tunnel"` (`modules/tunnel`, `env = "uat"`, `role = "uat"`, `routes`, `alert_on_down = false`);
  - `module "uat_alerts"` (`modules/alert-topic`, name `uat-alerts`, compartment `ai/uat`, email `var.alert_email`);
  - tags `env = "uat"`, `stack = "global"`.
- [X] T017 Add `ssh-uat` (owner `global:uat_tunnel`) to `records_owned_elsewhere` in `stacks/global/domain_appliedintelligent_com.tf` (research R12).
- [X] T018 [P] Add the outputs `uat_tunnel_id`, `uat_token_secret_id` and `uat_access_secret_id` (ids only) to `stacks/global/outputs.tf`.
- [X] T019 Add `hashicorp/random ~> 3.9` to `stacks/global/versions.tf` (used by the tunnel module), regenerate `stacks/global/.terraform.lock.hcl` for `linux_arm64` and `linux_amd64`, and regenerate `stacks/global/README.md`. T015 passes.
- [X] T020 Run `pre-commit run --all-files`, `scripts/run-tests.sh` and a local `terraform -chdir=stacks/global plan` if credentials allow (else rely on `plan.yml`). Open PR 2 "Add the permanent uat tunnel, ssh-uat behind Access and the uat alert topic". Expect about 10 to add and 0 to destroy. State: cost 0 USD; no uat test needed (not server-level).
- [ ] T021 (owner) Merge PR 2, apply `global` with the reviewed counts, and confirm the `uat-alerts` subscription email. Check that a fresh global plan and `drift.yml` show no changes. Record both in `docs/proofs/0005-uat-environment.md`.

**Checkpoint**: the uat tunnel exists (inactive), `ssh-uat` is behind Access, and the uat vault holds both tokens.

---

## Phase 3: User Story 1 — The owner creates a uat server from any branch with one button (P1) 🎯 MVP

**Goal**: one button builds the uat network and server from the chosen branch, with no approval
click, and lists the handover.

**Independent Test**: run `uat.yml create` on a branch; the run finishes without a further click,
and its summary lists everything pons needs (spec US1).

### Tests for User Story 1

- [X] T022 [P] [US1] Write `stacks/uat/tests/uat.tftest.hcl` with mocked `oci` and `time` providers and mocked lookups. Assert:
  - `module.network` uses `../../modules/network`, with cidr 10.20.0.0/16, subnet `uat` 10.20.1.0/24, `bastion_subnet_key = "uat"` and a closed bastion;
  - `module.server["uat"]` uses `../../modules/server` with 1 core, 6 GB, 50 GB;
  - the outputs `ssh_hostname`, `private_ips`, `instance_ids`, `tags`, `compartment`, `access_secret_id`, `branch`, `commit` and `created_at` exist, and none is sensitive.
- [X] T023 [P] [US1] Add `servers` validation cases to `stacks/uat/tests/uat.tftest.hcl`, with `expect_failures`:
  - two entries;
  - a key other than `uat`;
  - 2 cores;
  - 12 GB;
  - 150 GB;
  - 40 GB boot.
  Constraints per data-model.md Servers list.key, .ocpus, .memory_gb, .boot_gb, .subnet.

### Implementation for User Story 1

- [X] T024 [US1] Write `var.servers` in `stacks/uat/servers.tf`, per data-model.md Servers list.key, Servers list.ocpus, Servers list.memory_gb, Servers list.boot_gb and Servers list.subnet. Default `{ uat = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "uat" } }`. Per-entry validations copy prod's; this task adds the uat narrowing: exactly one entry keyed `uat`, and the cost cap (totals ≤ 1 core, 6 GB, 100 GB). Each message names the server. T023 passes.
- [X] T025 [US1] Write `stacks/uat/variables.tf`: `tenancy_ocid`, `region`, `oci_profile` (as prod), and the inputs below. Each is typed, described and validated (data-model.md "Inputs set by the workflow"):
  - `run_branch` (non-empty);
  - `run_commit` (40 hex characters);
  - `availability_domain_offset` (whole number ≥ 0);
  - `ssh_hostname` (default `ssh-uat.appliedintelligent.com`);
  - `ssh_public_keys` (optional list).
- [X] T026 [US1] Write `stacks/uat/main.tf` (data-model.md "Looked up by name" and "Resources per run"):
  - `locals` with tags (`env = "uat"`, `stack = "uat"`, `created_at`) and the AD list;
  - lookups: `ai` → `uat` compartments, availability domains, `server-uat-tunnel-token`, `pons-access-ci` and `uat-alerts`, each by name with a postcondition "exactly one";
  - `time_static.created_at`;
  - `module "network"` per research R4;
  - `module "server"` with `for_each = var.servers`, nsg `internal` only, `token_secret_id` and `alarm_topic_id` from the lookups, ssh keys from `keys/*.pub`.
  No `terraform_remote_state`.
- [X] T027 [US1] Write `stacks/uat/outputs.tf` per data-model.md "Outputs (handover, FR-004)". T022 passes.
- [X] T028 [US1] Write `.github/workflows/uat.yml`, create path, per contracts/uat-workflows.md `uat.yml` steps 2–5:
  - `workflow_dispatch` input `action`, `run-name`;
  - environment `uat`; permissions `contents: read`, `statuses: write`;
  - OCI config via `scripts/ci-oci-config.sh`;
  - `TF_VAR_run_branch` and `TF_VAR_run_commit`;
  - init with partial backend config, then plan to `tfplan`;
  - apply through `scripts/capacity-retry.sh run stacks/uat "<counts of that plan>"`;
  - the NAT-limit message pointing to runbook `uat-nat-limit`;
  - the handover table in `$GITHUB_STEP_SUMMARY` from `terraform output -json`.
  Pin actions by SHA, as the other workflows do.
- [X] T029 [US1] Generalise the usage comment in `scripts/capacity-retry.sh` from "prod only" to prod and uat. Add a case to `scripts/tests/capacity-retry.test.sh` whose tainted-instance line is `module.server["uat"]`.
- [X] T030 [US1] Regenerate `stacks/uat/README.md` with terraform-docs, and add a short "How to use" section: button, handover, destroy, reaper.

**Checkpoint**: `uat.yml create` builds a uat from any branch (after T001, T012 and T021).

---

## Phase 4: User Story 2 — uat can never touch or reach prod (P1)

**Goal**: own network, own credential and own state; no Cloudflare or prod credential in any uat
run.

**Independent Test**: the uat credential is refused on prod and prod state; the uat server cannot
connect to prod or read prod tokens (spec US2).

### Tests for User Story 2

- [X] T031 [P] [US2] Write `scripts/tests/uat-root.test.sh`: fail if any `stacks/uat/*.tf` or `stacks/uat/.terraform.lock.hcl` mentions `cloudflare`, `terraform_remote_state` or `random`. Add isolation assertions to `stacks/uat/tests/uat.tftest.hcl`:
  - the VCN cidr is not prod's 10.10.0.0/16 or dev's 10.30.0.0/16;
  - the compartment lookup names `uat`;
  - no peering or DRG resource;
  - the server is not in `db-client` or `mysql`.

### Implementation for User Story 2

- [X] T032 [US2] Make T031 pass with no new resources; any fix goes in `stacks/uat/main.tf`.
- [ ] T033 (owner) [US2] Configure GitHub environment `uat`: deployment branches "All branches", no reviewer. Secrets: only the `terraform-uat` key and the backend config. Confirm that no repository-level secret exists that grants cloud access, that `everyday-apply` and `identity-apply` accept `main` only, and that `everyday-plan` and `identity-plan` accept same-repository branches (spec 001 R7). Confirm GitHub sends you failed-workflow notifications, and that you are the last editor of the reaper's cron (FR-005). Record the screenshot or settings export in `docs/proofs/0005-uat-environment.md` (contracts/uat-workflows.md "Environment").

**Checkpoint**: a branch running `uat.yml` holds only the uat credential.

---

## Phase 5: User Story 3 — The owner and pons reach the uat server only through Access (P1)

**Goal**: the uat server joins the permanent uat tunnel, with SSH only at `ssh-uat` behind
Access.

**Independent Test**: SSH works with an email login and with the `uat-ci` token, and is refused
without either; boot data holds no token (spec US3).

### Tests for User Story 3

- [X] T034 [P] [US3] Add to `stacks/uat/tests/uat.tftest.hcl`:
  - `module.server["uat"]` gets `token_secret_id` from the `server-uat-tunnel-token` lookup;
  - `assign_public_ip = false`;
  - legacy IMDS is off;
  - the rendered boot data contains the secret's OCID and no token-shaped value (reusing the server module's existing assertion style).

### Implementation for User Story 3

- [X] T035 [US3] Make T034 pass in `stacks/uat/main.tf`. Make sure the handover's `access_secret_id` is the uat `pons-access-ci` id (research R13).

**Checkpoint**: verified for real in T060 (steps 2, 3 and 9).

---

## Phase 6: User Story 4 — Nothing is left running: destroy button and 3-hour reaper (P1)

**Goal**: destroy removes every run resource; the hourly reaper removes any uat older than 3 hours,
judged from OCI's own creation time.

**Independent Test**: destroy empties `ai/uat` and the uat state; a forgotten uat is reaped after
3 hours (spec US4).

### Tests for User Story 4

- [X] T036 [P] [US4] Write `scripts/tests/uat-age.test.sh`: a table over `scripts/uat-age.sh decide <now> <times…>` with every row of contracts/uat-workflows.md "`scripts/uat-age.sh decide`":
  - no times → `nothing`;
  - 2 h 59 min → `keep`;
  - 3 h 01 min → `expired`;
  - one young and one old → `expired`;
  - unparseable → `expired`;
  - 10 minutes in the future → `expired`;
  - 4 minutes in the future → `keep`.

### Implementation for User Story 4

- [X] T037 [US4] Write `scripts/uat-age.sh` (research R6):
  - `decide` is pure, with UTC ISO-8601 parsing in bash/`date`;
  - `list` prints the `time-created` of every VCN and instance in `ai/uat` with the OCI CLI;
  - header comment and usage as `scripts/capacity-retry.sh`.
  T036 passes.
- [X] T038 [US4] Add the destroy path to `.github/workflows/uat.yml` (contracts/uat-workflows.md "destroy"; research R8):
  - read `commit` from `terraform output -json`, fetch and check out that SHA, falling back to `main` with a summary note;
  - `terraform plan -destroy -out=tfplan`, then `terraform apply tfplan`;
  - `scripts/uat-age.sh list`: any line left → exit 1 with "orphan", pointing to runbook `uat-orphan`;
  - with an empty state, succeed with "nothing to destroy".
  Put the destroy steps in a script, `scripts/uat-destroy.sh`, so the reaper reuses them.
- [X] T039 [US4] Write `.github/workflows/uat-reaper.yml` (contracts/uat-workflows.md `uat-reaper.yml`):
  - `schedule: "17 * * * *"` and `workflow_dispatch`;
  - environment `uat`; `concurrency: { group: uat, cancel-in-progress: false }`;
  - steps: `uat-age.sh list` → `decide` → on `expired`, run `scripts/uat-destroy.sh`;
  - summary with the decision, the ages and what was destroyed.
- [X] T040 [US4] Add a test to `stacks/uat/tests/uat.tftest.hcl` that every taggable resource carries `created_at` (built in T026/T027).

**Checkpoint**: destroy and the reaper work from `main` and from a deleted branch's commit.

---

## Phase 7: User Story 7 — Server-level changes cannot merge untested (P1)

**Goal**: server-level PRs show a red `uat-tested` status until a uat create succeeds on their head
commit; the constitution exception ends.

**Independent Test**: a PR touching `modules/server/` shows red, and turns green after
`uat.yml create` on that SHA (spec US7).

### Tests for User Story 7

- [X] T041 [P] [US7] Write `scripts/tests/server-level.test.sh`: a table over `scripts/server-level.sh match <paths…>`:
  - `modules/server/main.tf` → match;
  - `modules/network/nsg.tf` → match;
  - `stacks/uat/main.tf` → match;
  - `stacks/global/budget.tf` → none;
  - `docs/runbook.md` → none;
  - `modules/servers-old/x` → none (prefix boundary).

### Implementation for User Story 7

- [X] T042 [US7] Write `scripts/server-level-paths.txt` (`modules/network/`, `modules/server/`, `stacks/uat/`) and `scripts/server-level.sh` (research R10). `match` is pure; `diff <base> <head>` feeds `git diff --name-only` into `match`. T041 passes.
- [X] T043 [US7] Add the job `uat-required` to `.github/workflows/checks.yml` (contracts/uat-workflows.md "`checks.yml` job `uat-required`"):
  - same-repository pull requests only;
  - permissions `statuses: write`, `contents: read`;
  - sets the commit status `uat-tested` on the head SHA with `gh api repos/{owner}/{repo}/statuses/<sha>`.
- [X] T044 [US7] Add the final create step to `.github/workflows/uat.yml`: commit status `uat-tested` = `success` with the run URL, on `github.sha`.
- [X] T045 [P] [US7] Create `.github/pull_request_template.md` with sections for cost, the plan reviewed, `allow-destroy` reason, and a "Server-level change" checkbox with uat create and pons run links (research R10).
- [X] T046 [US7] Remove the Active Exception row "VI: uat test for server-level changes" from `.specify/memory/constitution.md`. Bump the version as a PATCH and set Last Amended; say why in the Sync Impact comment if the file keeps one.
- [X] T047 [P] [US7] Add runbook entry `uat-test` to `docs/runbook.md`: when a uat run is required, the steps (create → pons → destroy), and how to read the `uat-tested` status.

---

## Phase 8: User Story 8 — Tests prove isolation and the reaper without touching the cloud (P1)

**Goal**: every guard in FR-016 has a test, and breaking any guard fails one.

**Independent Test**: `scripts/run-tests.sh` passes; each mutation listed below fails a test (spec
US8).

- [X] T048 [US8] Check `stacks/uat/tests/uat.tftest.hcl` against FR-016 item by item, and add any missing assertion:
  - prod modules;
  - range, compartment and vault;
  - no peering, internet gateway or public IP;
  - own NAT gateway;
  - no Cloudflare;
  - tags and `created_at`;
  - alarms to `uat-alerts`.
  The global-side items are in T015; the age rule is in T036.
- [X] T049 [US8] On a scratch branch (not pushed), apply each mutation from quickstart.md "Offline checks" one at a time, and confirm a test fails. Restore it. Record the results in the PR description.

---

## Phase 9: User Story 5 — Only one uat at a time (P2)

**Goal**: create refuses while any uat exists; all uat runs are serialised.

**Independent Test**: a second create names the existing uat and changes nothing (spec US5).

- [X] T050 [US5] Add the guard step at the start of create in `.github/workflows/uat.yml` (research R7; contracts/uat-workflows.md create step 1):
  - `terraform show -json` resource count > 0, or `scripts/uat-age.sh list` non-empty → exit 1;
  - print `branch`, `commit`, `created_at` and the reaper deadline.
  Never use a `terraform state` subcommand.
- [X] T051 [US5] Add `concurrency: { group: uat, cancel-in-progress: false }` to `.github/workflows/uat.yml`, matching the reaper. Add `-lock-timeout=5m` to every Terraform call in both workflows and in `scripts/uat-destroy.sh`.

---

## Phase 10: User Story 6 — uat has the same alarms as prod, on a low-priority channel (P2)

**Goal**: down, CPU and memory alarms from the server module, sent to `uat-alerts`; nothing fires
on a normal destroy.

**Independent Test**: the uat alarms exist on `uat-alerts`; a destroy sends no alarm email (spec
US6).

- [X] T052 [P] [US6] Add to `stacks/uat/tests/uat.tftest.hcl`: the server's three alarms exist, each with a severity and a runbook name, and their destination is the `uat-alerts` lookup and never a topic named `prod-alerts`.
- [X] T053 [US6] Make T052 pass in `stacks/uat/main.tf`; it should already hold from T026.
- [X] T054 [P] [US6] Add to `docs/runbook.md`: a note under `server-down`, `server-cpu` and `server-memory` that `uat-uat` alarms arrive on `uat-alerts` and are low priority (check whether a uat is running, else ignore); and entries `uat-nat-limit`, `uat-reaper-failed` and `uat-orphan`.

---

## Phase 11: Polish, PR 3 and proofs

- [X] T055 [P] Change `.github/workflows/plan.yml` so that root `uat` plans in environment `uat` with concurrency group `uat`, and every other root is unchanged (research R9; Complexity Tracking; contracts/uat-workflows.md `plan.yml`). Confirm `apply.yml` options and `drift.yml` do not list `uat`.
- [X] T056 [P] Mention the uat tokens (`server-uat-tunnel-token` and `pons-access-ci` in `uat-vault`, rotated by an apply of global with `replace`) in `docs/runbook.md` `tunnel-token-rotate` and `access-token-rotate`.
- [X] T057 [P] Update the uat sections of `terra Infrastructure Repository Build Guide.md` (plan.md "Guide deviations"): own NAT gateway, permanent tunnel in global, age from OCI creation time, 50 GB, handover summary, `uat-tested` status. Fix the stale "no Tunnel" line.
- [X] T058 [P] Update `CLAUDE.md` "Current state" with spec 005 in code, its PRs, and the owner steps (NAT limit, applies, proofs).
- [X] T059 Run `pre-commit run --all-files` and `scripts/run-tests.sh` (all suites, including both script tests). Open PR 3 "Add the throwaway uat environment (button, reaper, uat-tested check)" with:
  - the uat plan comment;
  - cost: under 1 cent per run within the 4-core, 24 GB allowance, about 0.07 USD on the strict reading; expected monthly at about 10 runs: under 0.10 USD, or about 0.66 USD strict;
  - the constitution exception removal;
  - a note that this PR is itself proved by its first uat runs.
- [ ] T060 (owner) Before merging PR 3, run quickstart.md "Real runs" steps 1–11 from the PR branch (record the time from button to SSH, SC-001), including a pons run and a reaped forgotten uat. Record each in `docs/proofs/0005-uat-environment.md`, together with the research verify list outcomes (alarm destination right, metadata-only secret read, no alarm on destroy).
- [ ] T061 (owner) Merge PR 3. Check the next invoice for the uat lines (quickstart step 12) and record it.

---

## Dependencies & Execution Order

### Phase dependencies

- **T001 (NAT limit)** blocks every real uat run (T060), but not code or tests.
- **Phase 2a (PR 1)** → applied (T012) before **Phase 2b's** apply (T021).
- **Phase 2b (PR 2)** → applied (T021) before any real uat create.
- **Phase 1** → before Phases 3–10 (stack skeleton).
- **Phase 3 (US1)** comes before US2, US3, US5 and US6, which extend the same stack and workflow.
- **Phase 6 (US4)** needs T028 (workflow file) and provides `scripts/uat-destroy.sh` for the reaper.
- **Phase 7 (US7)** needs T028 for T044; the rest is independent.
- **Phase 8 (US8)** comes after the stories whose tests it audits.
- **Phase 11** comes last; T060 needs T001, T012 and T021.

### Story dependency graph

```text
PR1 (2a) ──apply──▶ PR2 (2b) ──apply──┐
Setup (1) ──▶ US1 ──┬─▶ US2 ──┐        │
                    ├─▶ US3 ──┤        │
                    ├─▶ US4 ──┼─▶ US8 ─┼─▶ Polish/PR3 ──▶ T060 proofs (needs T001)
                    ├─▶ US5 ──┤        │
                    ├─▶ US6 ──┘        │
                    └─▶ US7 ───────────┘
```

### Within each story

Tests first and failing → implementation → the story's checkpoint.

## Parallel Examples

- **Phase 1**: T002, T004 and T005 together.
- **Phase 2a**: T008, T009 and T010 alongside T006–T007.
- **Phase 2b**: T013 and T015 together; T018 alongside T016–T017.
- **After US1**: the test tasks T031, T034, T036, T041 and T052 touch different files or different blocks; run them together, then implement each story's tasks in turn (most share `stacks/uat/main.tf` or `uat.yml`, so not [P]).
- **Phase 11**: T055–T058 together.

## Implementation Strategy

### MVP

PR 1 and PR 2 applied, plus US1 (create from a branch with handover). The MVP is not shippable
without US2 (isolation), US4 (destroy and reaper) and US5 (one at a time), because a uat that
nothing removes keeps costing money. PR 3 therefore carries all eight stories together.

### Incremental delivery

1. PR 1 (rights), then the owner applies it and runs the scope proof.
2. PR 2 (permanent uat pieces), then the owner applies it and confirms the subscription.
3. PR 3, built story by story in the order above, each checkpoint verified offline. Then the owner
   runs the real proofs from the PR branch (T060) and merges.

### Notes

- No apply, destroy or uat button press by an agent.
- Never `-target`, `-lock=false` or `terraform state`.
- Every new `.tf` file is covered by `terraform fmt`, `validate`, `tflint` and `trivy` through pre-commit.
