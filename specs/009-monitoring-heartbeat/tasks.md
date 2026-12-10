---

description: "Task list for the monitoring heartbeat: an outside check that notices when monitoring goes silent"
---

# Tasks: Monitoring Heartbeat — an outside check that notices when monitoring goes silent

**Input**: Design documents from `specs/009-monitoring-heartbeat/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 5, FR-013). Each story's test tasks
come first and must fail before their implementation exists. All are `terraform test` runs, plan
only, with mocks.

**Organization**: grouped by user story. **Delivery is three PRs in a fixed order** (research R9):

- **PR 1, bootstrap**: Phase 2. pons may read `pons-betterstack-heartbeat`. Applied before PR 2.
- **PR 2, prod**: Phases 1 and 3–8. The heartbeat is created paused, with its secret and output.
- **PR 3, switch-on**: Phase 9. Only after the linked pons change sends signals.

**Agent rule**: tasks marked **(owner)** are done only by the owner. They are:
- applies, with the reviewed counts;
- reads with real credentials;
- Better Stack console checks;
- recording proofs.

Agents run `plan`, tests and checks. They never apply, and never read `*.tfvars`, state, keys or
secret contents (CLAUDE.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: the user story (US1–US5) the task serves

---

## Phase 1: Setup (Shared Infrastructure, PR 2)

**Purpose**: the module skeleton that every story builds on.

- [X] T001 Create `modules/heartbeat/versions.tf`: `required_version = ">= 1.12"`, providers `betteruptime` (`BetterStackHQ/better-uptime`, `>= 0.22`) and `oci` (`oracle/oci`, `>= 9.15`). No provider blocks (constitution V).
- [X] T002 Create `modules/heartbeat/variables.tf` with every input in contracts/heartbeat-module.md Inputs, each typed, described and validated:
  - `period_seconds` (default 60) and `alert_after_seconds` (default 300) carry the limits from data-model.md `Heartbeat.period` and `Heartbeat.grace`;
  - `secret_name` matches `^pons-[a-z0-9-]+$`;
  - `tags` must include `env`, `role`, `stack`;
  - `severity` and `runbook_entry` follow `modules/uptime-monitor/variables.tf`.
- [X] T003 Create empty `modules/heartbeat/main.tf` and `modules/heartbeat/outputs.tf`, and `modules/heartbeat/tests/heartbeat.tftest.hcl` with `mock_provider "betteruptime"` (override `betteruptime_heartbeat` so `url` returns `https://uptime.betterstack.com/api/v1/heartbeat/mock-token`) and `mock_provider "oci"`. Use test variables `name = "prod alertmanager"`, `enabled = false`, `secret_name = "pons-betterstack-heartbeat"`, a mock `vault`, and `tags = { env = "prod", role = "monitoring", stack = "prod", managed_by = "terra" }`.

**Checkpoint**: `terraform -chdir=modules/heartbeat init -backend=false && terraform -chdir=modules/heartbeat validate` passes.

---

## Phase 2: Foundational — PR 1, bootstrap (applied before PR 2's apply)

**Purpose**: pons may read the secret, and servers may not (FR-010, FR-011). This is on its own
branch from `main`, e.g. `009-bootstrap-heartbeat-read`.

- [X] T004 Add a run to `bootstrap/tests/invariants.tftest.hcl`, after the `pons-mysql-admin` assert. It asserts that pons's `policy_statements` contain `target.secret.name = 'pons-betterstack-heartbeat'`, and that no server identity's statements name it. Confirm it fails.
- [X] T005 Add `"pons-betterstack-heartbeat"` to the `pons_secret_names` default in `bootstrap/variables.tf`, with the comment `# Outside heartbeat address, read by pons to configure Alertmanager (spec 009 FR-010).` This sets data-model.md `Heartbeat secret.reader`. T004 now passes.
- [X] T006 [P] Add a row to `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md`: `pons-betterstack-heartbeat | prod-vault | {"url"} of the Better Stack heartbeat | prod stack (spec 009) | pons`. Mark brief 9 in the "Later briefs" line as done.
- [X] T007 Run `scripts/run-tests.sh` and `pre-commit run --all-files`, then `terraform -chdir=bootstrap plan` where credentials allow. Expect 1 policy updated in place. Done locally: 22/22 bootstrap tests, fmt, tflint, terraform-docs (trivy and pre-commit are not installed here; CI runs them). The real plan comes from `plan.yml` on the PR.
- [X] T008 Open PR 1, titled "Let pons read the prod monitoring heartbeat address (no spend)". Body: counts `0 to add, 1 to change, 0 to destroy`; cost 0 USD; uat test not required; rollback is a revert.
- [X] T009 (owner) Merge PR 1 and apply bootstrap with the reviewed counts. Done 2026-12-10 with the owner's go-ahead: #54 merged as `1c010e6`, `apply.yml` run 48576898193, 0/1/0.

**Checkpoint**: PR 1 applied. PR 2's stories can start in code before this; only PR 2's apply waits.

---

## Phase 3: User Story 1 — The owner is told when monitoring itself goes silent (P1) 🎯 MVP

**Goal**: one heartbeat, 60 s period, alert at 300 s of silence, owner emailed, named with its
severity, runbook entry and tags.

**Independent Test**: the module and prod tests pass, and the prod plan adds the heartbeat with
those settings.

### Tests for User Story 1

- [X] T010 [P] [US1] In `modules/heartbeat/tests/heartbeat.tftest.hcl`, add run `timing_and_notifications`, which asserts:
  - `period == 60` and `period + grace == 300` (data-model.md `Heartbeat.period`, `Heartbeat.grace`);
  - `email == true` and `sms`, `call`, `push`, `critical_alert` all false (data-model.md `Heartbeat.email`, `Heartbeat.sms, call, push, critical_alert`).
- [X] T011 [P] [US1] In the same file, add run `name_carries_severity_runbook_tags`. It asserts the name equals `CRITICAL monitoring-silent prod alertmanager managed_by=terra env=prod stack=prod role=monitoring` (data-model.md `Heartbeat.name`).
- [X] T012 [P] [US1] In the same file, add runs `period_too_short` (`period_seconds = 20`) and `alert_not_after_period` (`alert_after_seconds = 60`), each with `expect_failures` on its variable.

### Implementation for User Story 1

- [X] T013 [US1] In `modules/heartbeat/main.tf`, add `resource "betteruptime_heartbeat" "this"`:
  - name from `"${var.severity} ${var.runbook_entry} ${var.name} managed_by=terra env=… stack=… role=…"`, built from `var.tags` (data-model.md `Heartbeat.name`);
  - `period = var.period_seconds` and `grace = var.alert_after_seconds - var.period_seconds` (research R1);
  - `email = true`, and `sms`, `call`, `push`, `critical_alert` false (research R4).

  Add a header comment citing spec 009 and constitution X. T010–T012 pass.
- [X] T014 [US1] In `stacks/prod/heartbeat.tf`, add `module "monitoring_heartbeat"` (source `../../modules/heartbeat`), per contracts/prod-and-bootstrap.md PR 2:
  - `name = "prod alertmanager"`;
  - `secret_name = "pons-betterstack-heartbeat"`;
  - `vault = local.vault`;
  - `tags = merge(local.tags, { role = "monitoring" })`.
- [X] T015 [US1] Add `## monitoring-silent` to `docs/runbook.md`, after `## site-down`, with the five parts in contracts/prod-and-bootstrap.md Runbook entry: Means, Check, Switch on, Maintenance, Rotate (FR-007).

**Checkpoint**: the module tests pass, and prod validates with the module.

---

## Phase 4: User Story 2 — No false alarms before monitoring is installed (P1)

**Goal**: the heartbeat is created paused (FR-004).

**Independent Test**: the default plan shows `paused = true`.

### Tests for User Story 2

- [X] T016 [P] [US2] In `modules/heartbeat/tests/heartbeat.tftest.hcl`, add run `paused_when_not_enabled`: `enabled = false` gives `betteruptime_heartbeat.this.paused == true` and output `paused == true` (data-model.md `Heartbeat.paused`).
- [X] T017 [P] [US2] In `stacks/prod/tests/prod.tftest.hcl`, add run `heartbeat_paused_by_default`. It asserts `module.monitoring_heartbeat.paused == true` with no override of `monitoring_heartbeat_enabled`. Add a `betteruptime_heartbeat` override to the existing `mock_provider "betteruptime"` if `url` needs a value.

### Implementation for User Story 2

- [X] T018 [US2] In `modules/heartbeat/main.tf`, set `paused = !var.enabled`. In `modules/heartbeat/outputs.tf`, add outputs `heartbeat_id` and `paused` (contracts/heartbeat-module.md Outputs).
- [X] T019 [US2] Add `monitoring_heartbeat_enabled` (bool, default `false`; data-model.md Switch-on setting) to `stacks/prod/variables.tf`, worded like `sites_monitored`: "Turns the outside heartbeat on. False (paused) until pons's Alertmanager sends signals; PR 3 of spec 009 sets it." Pass it as `enabled` in `stacks/prod/heartbeat.tf`. T016 and T017 pass.

**Checkpoint**: the default plan has the heartbeat paused.

---

## Phase 5: User Story 3 — A small follow-up change switches it on (P1)

**Goal**: one setting turns the heartbeat on in place, and the address stays the same (FR-005).

**Independent Test**: with `monitoring_heartbeat_enabled = true`, the plan shows the heartbeat unpaused and nothing else different.

### Tests for User Story 3

- [X] T020 [P] [US3] In `modules/heartbeat/tests/heartbeat.tftest.hcl`, add run `on_when_enabled`: `enabled = true` gives `paused == false`, with period, grace and name the same as in T010/T011.
- [X] T021 [P] [US3] In `stacks/prod/tests/prod.tftest.hcl`, add run `heartbeat_switch_on`: `monitoring_heartbeat_enabled = true` gives `module.monitoring_heartbeat.paused == false`.

### Implementation for User Story 3

- [X] T022 [US3] Check that no attribute of `betteruptime_heartbeat.this` depends on `var.enabled` except `paused`, so switching on is an in-place change (research R3). Document this in the `monitoring_heartbeat_enabled` description and in the module README's usage note. T020 and T021 pass.

**Checkpoint**: switching on is a one-attribute change.

---

## Phase 6: User Story 4 — The address reaches pons through the prod vault, never by hand (P1)

**Goal**: the address is in `prod-vault` as `pons-betterstack-heartbeat`, and only the secret id is output (FR-008, FR-009).

**Independent Test**: the tests show the secret's name, tags and content, and no output carrying the address.

### Tests for User Story 4

- [X] T023 [P] [US4] In `modules/heartbeat/tests/heartbeat.tftest.hcl`, add run `address_in_vault_only`. It asserts:
  - `oci_vault_secret.this.secret_name == "pons-betterstack-heartbeat"` and `freeform_tags` equal the input tags (data-model.md `Heartbeat secret.secret_name`, `Heartbeat secret.tags`);
  - `jsondecode(base64decode(...content))` is `{ url = <mock url> }` (data-model.md `Heartbeat secret.content`);
  - no module output contains the string `mock-token`.
- [X] T024 [P] [US4] In the same file, add run `secret_name_must_be_pons`: `secret_name = "server-heartbeat"` with `expect_failures = [var.secret_name]`.
- [X] T025 [P] [US4] In `stacks/prod/tests/prod.tftest.hcl`, add run `heartbeat_handover`. It asserts `output.monitoring_heartbeat_secret_id` is set, and that no prod output contains the mocked address's token.

### Implementation for User Story 4

- [X] T026 [US4] In `modules/heartbeat/main.tf`, add `resource "oci_vault_secret" "this"`, modelled on `modules/access/main.tf`'s `ci` secret:
  - `compartment_id`, `vault_id` and `key_id` from `var.vault`;
  - `secret_name = var.secret_name`;
  - description naming runbook `monitoring-silent`;
  - `secret_content { content_type = "BASE64", content = sensitive(base64encode(jsonencode({ url = betteruptime_heartbeat.this.url }))) }`;
  - `freeform_tags = var.tags`.

  The prod stack writes it (data-model.md `Heartbeat secret.writer`).

  Add output `secret_id`. Do **not** output `url` (data-model.md `Heartbeat.url`; research R2).
- [X] T027 [US4] Add output `monitoring_heartbeat_secret_id` (data-model.md `Heartbeat secret.id`) to `stacks/prod/outputs.tf`, described as "Vault secret id of the outside heartbeat address (pons-betterstack-heartbeat); pons reads the value with its own credential (spec 009)." T023–T025 pass.

**Checkpoint**: the address reaches the vault, and no output carries it.

---

## Phase 7: User Story 5 — Tests prove the settings without touching the outside service (P1)

**Goal**: the full suite runs with no credentials, and each guard fails when it is broken (FR-013).

**Independent Test**: `scripts/run-tests.sh` passes. Changing period, grace or the pause in code makes a test fail.

- [X] T028 [US5] Confirm `scripts/run-tests.sh` finds `modules/heartbeat/tests`. Add it if the script lists roots explicitly. Run the whole suite with no cloud credentials set; all runs pass.
- [X] T029 [US5] As a mutation check, set `grace` to 300 in `modules/heartbeat/main.tf`, then `paused` to `false`, then output `url`. Confirm T010, T016 and T023 fail in turn, then revert each change. Note the result in the PR 2 body. Done: each break fails its test. Because a test can only check the outputs it names, `scripts/tests/heartbeat-address.test.sh` was added: it fails if any output in `modules/heartbeat` or `stacks/prod` carries `.url` or the whole heartbeat.

**Checkpoint**: FR-002, FR-004, FR-005, FR-006 and FR-009 are each guarded by a failing-when-broken test.

---

## Phase 8: Polish, PR 2 and owner steps

- [X] T030 [P] Generate `modules/heartbeat/README.md` with `terraform-docs markdown table --output-file README.md modules/heartbeat`. Add a top section: purpose, never outputs the address, rotation through `apply.yml replace` (research R6). Regenerate `stacks/prod/README.md`.
- [X] T031 [P] Update `terra Infrastructure Repository Build Guide.md`. The "Outside uptime and heartbeat check" row: 60 s period, alert at 5 minutes of silence, created paused, the address in `prod-vault` as `pons-betterstack-heartbeat` (not a sensitive output), status page deferred until there are users. Handover table: the URL becomes `monitoring_heartbeat_secret_id`. Link spec 009 from the build order.
- [X] T032 [P] Update `CLAUDE.md`: in "Current state", add spec 009 in code (`modules/heartbeat`, `stacks/prod/heartbeat.tf`, paused, `pons-betterstack-heartbeat`, owner steps PR 1/PR 2 applies, proofs, PR 3 switch-on; linked pons work is Alertmanager's watchdog route). Under Planned architecture, change "Better Stack heartbeat URL" in the outputs list to the secret id.
- [X] T033 [P] Create `docs/proofs/0009-monitoring-heartbeat.md` in the format of `docs/proofs/0007-prod-media-storage.md`: part 1, rows for quickstart §2.1–2.6; part 2, rows for quickstart §3.1–3.3. Leave the Result columns empty.
- [X] T034 Run `pre-commit run --all-files`, `scripts/run-tests.sh` and `terraform -chdir=stacks/prod plan` where credentials allow. Expect `2 to add, 0 to change, 0 to destroy`, and the address not in the plan text (quickstart §2.1). Done: local suite 25 suites and 8 script tests pass; CI `plan (prod)` on #55 (run 48574910466) shows `2 to add, 0 to change, 0 to destroy`, and the address is not in the plan text; bootstrap plan on #54 shows `0/1/0`.
- [X] T035 Open PR 2, titled "Add the paused outside heartbeat for prod monitoring (no spend)". Body:
  - counts `2/0/0`;
  - cost 0 USD (1 of 10 free heartbeats, free vault secret);
  - uat test not required;
  - rollback is a revert with `allow-destroy`;
  - the linked pons change (the Alertmanager watchdog to the address);
  - the T029 results.
- [X] T036 (owner) Merge PR 2 after T009, and apply prod with `2/0/0`. Done 2026-12-10 with the owner's go-ahead: #55 merged as `0b4c57f`, `apply.yml` run 48579876376, 2/0/0; the existing token created the heartbeat (R8 settled). If the token is refused for heartbeats (research R8 **verify**), create a token that covers them, update `BETTERUPTIME_API_TOKEN` in `everyday-plan`/`everyday-apply`, and re-run.
- [ ] T037 (owner) Run quickstart §2.2–2.6 and fill in part 1 of `docs/proofs/0009-monitoring-heartbeat.md`. Record the research R3 **verify** answer (whether paused heartbeats record signals) in research.md R3. Commit by PR: "Record the prod monitoring heartbeat proofs (no live change)".

---

## Phase 9: Switch-on — PR 3 (after the linked pons change sends signals)

- [ ] T038 (owner) Confirm signals arrive: the heartbeat shows recent signals, or pons reports HTTP 200 from Alertmanager's calls (research R3 fallback).
- [ ] T039 [US3] On a branch from `main`, set `monitoring_heartbeat_enabled = true` as its default in `stacks/prod/variables.tf`, updating the description. Plan: `0 to add, 1 to change, 0 to destroy`, with only `paused` changing. Open PR 3, titled "Switch on the outside heartbeat for prod monitoring (no spend)".
- [ ] T040 (owner) Merge PR 3 and apply with `0/1/0`. Run quickstart §3.2–3.3, including stopping signals for 7 minutes; the email should arrive 5–6 minutes after the last signal (SC-001). Fill in part 2 of the proof, and update `CLAUDE.md` "Current state" to say the heartbeat is on.

---

## Dependencies & Execution Order

- **Phase 1** → all PR 2 phases.
- **Phase 2 (PR 1)** is independent of PR 2's code, but T009 (its apply) must happen before T036.
- **US1 (Phase 3)** → US2, US3, US4: they extend the same resource and module call.
- **US2 → US3**: switch-on builds on the `enabled` variable.
- **US4** needs only US1, so it can run alongside US2/US3.
- **US5 (Phase 7)** after US1–US4.
- **Phase 8** after Phase 7. **Phase 9** after T037 and the linked pons change.

## Parallel Examples

- Test tasks within a story: T010, T011 and T012 together; T016 and T017; T020 and T021; T023, T024 and T025.
- Docs in Phase 8: T030, T031, T032 and T033 together.
- PR 1 (T004–T008) can run alongside Phases 1 and 3 of PR 2.

## Implementation Strategy

- **MVP**: Phases 1–3 plus US2 (Phase 4). A heartbeat that exists, paused, with correct timing. Never ship US1 without US2: an unpaused heartbeat with no signals alerts at once.
- **Then**: US4 (handover) and US5 (test sweep), so that PR 2 is complete. US3 is code-complete in PR 2, and its real step is PR 3.
- One stack per PR: bootstrap, prod, prod switch-on.
