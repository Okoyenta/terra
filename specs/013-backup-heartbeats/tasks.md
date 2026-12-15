---

description: "Task list for the backup heartbeats: outside checks that notice when a backup job stops"
---

# Tasks: Backup Heartbeats — outside checks that notice when a backup job stops

**Input**: Design documents from `specs/013-backup-heartbeats/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 6, FR-014). Each story's test tasks
come first and must fail before their implementation exists. All are `terraform test` runs, plan
only, with mocks, plus the two static script tests.

**Organization**: grouped by user story. **Delivery is two PRs now, then switch-ons** (research R10):

- **PR 1, bootstrap**: Phase 2. pons may read the six secrets. Applied before PR 2's apply.
- **PR 2, prod**: Phases 1 and 3–9. Six checks, all paused, with their secrets and output.
- **PR 3…, switch-ons**: Phase 10. One per job, only after the linked pons job signals.

**Agent rule**: tasks marked **(owner)** are done only by the owner: applies with the reviewed
counts, reads with real credentials, Better Stack console checks, recording proofs. Agents run
`plan`, tests and checks; they never apply, and never read `*.tfvars`, state, keys or secret
contents (CLAUDE.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: the user story (US1–US6) the task serves

---

## Phase 1: Setup (PR 2)

**Purpose**: the module bound and the empty wiring every story fills in.

- [X] T001 Create branch `013-backup-heartbeats-prod` from `main` for PR 2. Done: branch `013-backup-heartbeats-prod`; PR 1 on `013-bootstrap-backup-heartbeat-read`.
- [X] T002 In `modules/heartbeat/tests/heartbeat.tftest.hcl`, add runs `alert_after_a_year_refused` (`alert_after_seconds = 31536000`, `expect_failures = [var.alert_after_seconds]`) and `monthly_period_accepted` (`period_seconds = 2678400`, `alert_after_seconds = 2851200`; asserts `period == 2678400` and `period + grace == 2851200`). Confirm the first fails (research R1).
- [X] T003 In `modules/heartbeat/variables.tf`, extend the `alert_after_seconds` validation with `var.alert_after_seconds < 31536000` and its error message ("Better Stack takes period and grace under a year", spec 013 research R1). T002 passes; the existing module tests still pass.
- [X] T004 Create `stacks/prod/backup-heartbeats.tf` with a header comment (spec 013; what the checks watch; addresses only in the vault; switch-on per key; rotation via `apply.yml replace` on `module.backup_heartbeat["<key>"].betteruptime_heartbeat.this`), an empty `locals { backup_heartbeats = {} }`, and `module "backup_heartbeat"` (`for_each = local.backup_heartbeats`, source `../../modules/heartbeat`) passing `name`, `severity`, `runbook_entry = "backup-silent"`, `period_seconds`, `alert_after_seconds`, `secret_name` from `each.value`, `enabled = var.backup_heartbeats_enabled[each.key]`, `vault = local.vault`, `tags = merge(local.tags, { role = "backup" })` (contracts/prod-and-bootstrap.md PR 2; data-model.md `Backup check.secret tags`).
- [X] T005 Add `backup_heartbeats_enabled` to `stacks/prod/variables.tf`, after `monitoring_heartbeat_enabled`: type `object({ mysql_prod = optional(bool, false), mysql_staging = optional(bool, false), postgres_prod = optional(bool, false), postgres_staging = optional(bool, false), settings_export = optional(bool, false), restore_drill = optional(bool, false) })`, default `{}` (data-model.md `Switches.backup_heartbeats_enabled`). Description: one switch per backup check; all off until that job signals; changes only that check's paused state, in place, so its address and pons are unchanged (research R4). **Changed at implementation**: the object type silently drops a misspelt attribute (tested on Terraform 1.15), so the variable is a `map(bool)` with a validation of the six keys, read with `lookup(..., each.key, false)` (research R4).

**Checkpoint**: `terraform -chdir=stacks/prod validate` passes and `scripts/run-tests.sh` is green.

---

## Phase 2: Foundational — PR 1, bootstrap (applied before PR 2's apply)

**Purpose**: the production pons identity may read the six secrets; servers and `pons-uat-dev` may
not (FR-010, FR-011). Own branch from `main`, e.g. `013-bootstrap-backup-heartbeat-read`.

- [X] T006 Add a run to `bootstrap/tests/invariants.tftest.hcl`, after the `pons-betterstack-heartbeat` assert, that asserts pons's `policy_statements` name each of the six secrets in data-model.md `Backup check.Secret`, and that no server identity's statements name any of them. Confirm it fails.
- [X] T007 Add the six names to the `pons_secret_names` default in `bootstrap/variables.tf`, with the comment `# Backup heartbeat addresses, read by pons to configure the backup jobs (spec 013 FR-010).` T006 passes.
- [X] T008 [P] Add the same six names to `pons_prod_secrets` in `scripts/scope-proof.sh` and extend the comment's spec list with spec 013 FR-010. `bash scripts/tests/scope-proof-pons.test.sh` passes.
- [X] T009 [P] Add six rows to `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md` after `pons-betterstack-heartbeat`: `<name> | prod-vault | {"url"} of the Better Stack heartbeat for <job> | prod stack (spec 013) | pons`.
- [X] T010 Run `scripts/run-tests.sh` and `pre-commit run --all-files`; open PR 1, titled "Let pons read the backup heartbeat addresses (no spend)". Body: expected counts `0 to add, 1 to change, 0 to destroy` (confirm on `plan.yml`'s comment); cost 0 USD; uat test not required; rollback is a revert. Done: PR #85; local suite 28 suites and 15 script tests pass. pre-commit and trivy are not installed here; CI runs them.
- [X] T011 (owner) Merge PR 1 and apply bootstrap with the reviewed counts. Done 2026-12-15 with the owner's go-ahead: #85 merged as `075d2cc`, `apply.yml` run 49533681681, 0/1/0.

**Checkpoint**: PR 1 applied. PR 2's code can proceed before this; only PR 2's apply waits.

---

## Phase 3: User Story 1 — The owner is told when a nightly database backup stops (P1) 🎯 MVP

**Goal**: four nightly checks, 24 h period, alert at 30 h of silence, owner emailed.

**Independent Test**: the prod tests show the four checks with those settings.

### Tests for User Story 1

- [X] T012 [US1] In `stacks/prod/tests/prod.tftest.hcl`, add a section `# --- Spec 013: backup heartbeats ---` and run `backup_nightly_timing`. For each of `mysql_prod`, `mysql_staging`, `postgres_prod`, `postgres_staging`, assert `module.backup_heartbeat[key]`'s heartbeat has `period == 86400` and `period + grace == 108000` (data-model.md `Backup check.period`, `Backup check.grace`), `email == true`, and `sms`, `call`, `push`, `critical_alert` false (data-model.md `Backup check.email`). Confirm it fails. Done with T013 in one step (the rows were written with the wiring); T030's mutation check confirms the test fails when the timing is broken. The prod tests read module outputs `name`, `period_seconds`, `alert_after_seconds`, added to `modules/heartbeat/outputs.tf` because a test cannot see resources inside a module call; email and the paid channels stay covered by the module test `timing_and_notifications`.

### Implementation for User Story 1

- [X] T013 [US1] In `stacks/prod/backup-heartbeats.tf`, add the four nightly rows to `local.backup_heartbeats` with the names, severities, periods, alert-after values and secret names of data-model.md `Backup check` (keys `mysql_prod`, `mysql_staging`, `postgres_prod`, `postgres_staging`; names `prod mysql backup`, `staging mysql backup`, `prod postgres backup`, `staging postgres backup`, research R5). T012 passes.

**Checkpoint**: four nightly checks in the plan.

---

## Phase 4: User Story 2 — Settings export and restore drill (P1)

**Goal**: the weekly and monthly checks on their own schedules.

**Independent Test**: the prod tests show both with their period and grace.

### Tests for User Story 2

- [X] T014 [US2] In `stacks/prod/tests/prod.tftest.hcl`, add run `backup_weekly_monthly_timing`: `settings_export` has `period == 604800`, `period + grace == 691200`; `restore_drill` has `period == 2678400`, `period + grace == 2851200` (data-model.md `Backup check.period`, `Backup check.grace`). Confirm it fails. Done with T015; covered by T030's mutation check.

### Implementation for User Story 2

- [X] T015 [US2] Add rows `settings_export` (name `settings export`) and `restore_drill` (name `restore drill`) to `local.backup_heartbeats` per data-model.md `Backup check`. T014 passes.

**Checkpoint**: six checks in the plan.

---

## Phase 5: User Story 3 — Silent until their job runs, each switched on by itself (P1)

**Goal**: all six paused by default; one key turns one check on (FR-004, FR-005).

**Independent Test**: default plan all paused; one key on unpauses exactly that check.

### Tests for User Story 3

- [X] T016 [P] [US3] In `stacks/prod/tests/prod.tftest.hcl`, add run `backup_paused_by_default`: every `module.backup_heartbeat[k].paused == true` with no override (data-model.md `Backup check.paused`), and `length(module.backup_heartbeat) == 6`.
- [X] T017 [P] [US3] Add run `backup_switch_on_one`: `backup_heartbeats_enabled = { postgres_prod = true }` gives `paused == false` for `postgres_prod` and `true` for the other five; the check's name, period and grace are as in T012.
- [X] T018 [P] [US3] Add run `backup_switch_typo_refused`: `backup_heartbeats_enabled = { mysql_prd = true }` with `expect_failures = [var.backup_heartbeats_enabled]` (data-model.md `Switches.backup_heartbeats_enabled`). If `terraform test` reports a type error rather than an expected failure, replace the run with a note in the variable's description and record why in the PR body. Done: with the map and validation the run passes as an expected failure (see T005).

### Implementation for User Story 3

- [X] T019 [US3] Confirm that nothing in `stacks/prod/backup-heartbeats.tf` except `enabled` depends on `var.backup_heartbeats_enabled`, so a switch-on changes only `paused` in place (spec 009 R3). T016–T018 pass.

**Checkpoint**: one key, one check.

---

## Phase 6: User Story 4 — Addresses reach pons through the prod vault (P1)

**Goal**: six secrets, one output of ids, no address anywhere, within the free 10 (FR-008, FR-009, FR-015).

**Independent Test**: tests show secret names and content; the guard script passes; the allowance precondition fails when lowered.

### Tests for User Story 4

- [X] T020 [P] [US4] In `stacks/prod/tests/prod.tftest.hcl`, add run `backup_handover`: each check's `oci_vault_secret.this.secret_name` equals data-model.md `Backup check.Secret`, its content decodes to `{ url = <mock url> }` (data-model.md `Backup check.secret content`), `output.backup_heartbeat_secret_ids` has the six keys, and `jsonencode(output.backup_heartbeat_secret_ids)` does not contain `mock-token` (data-model.md `Output.backup_heartbeat_secret_ids`). Done as `backup_handover`: secret names checked on `local.backup_heartbeats` (the module test `address_in_vault_only` covers content), ids and no mocked address on the output.
- [X] T021 [P] [US4] Add run `heartbeats_within_free_allowance`: `betterstack_free_heartbeats = 6` with `expect_failures = [output.backup_heartbeat_secret_ids]` (data-model.md `Allowance.betterstack_free_heartbeats`).
- [X] T022 [P] [US4] In `scripts/tests/heartbeat-address.test.sh`, extend the pattern so an output whose value is a whole `module.backup_heartbeat` or `module.monitoring_heartbeat` fails, add the matching self-check cases (whole module fails; `module.backup_heartbeat[k].secret_id` passes), and cite spec 013 FR-009 in the header and message (research R7).

### Implementation for User Story 4

- [X] T023 [US4] Add `betterstack_free_heartbeats` to `stacks/prod/variables.tf` (number, default 10, validation 1–100, described as Better Stack's free heartbeat count; data-model.md `Allowance.betterstack_free_heartbeats`).
- [X] T024 [US4] Add output `backup_heartbeat_secret_ids` to `stacks/prod/outputs.tf`, after `monitoring_heartbeat_secret_id`: `{ for k, m in module.backup_heartbeat : k => m.secret_id }`, described as "Vault secret ids of the backup heartbeat addresses (pons-betterstack-*, JSON {\"url\"}), by job; pons reads the values with its own credential (spec 013).", with `precondition { condition = 1 + length(local.backup_heartbeats) <= var.betterstack_free_heartbeats; error_message = ... }` (research R8). T020–T022 pass.

**Checkpoint**: handover and allowance guarded.

---

## Phase 7: User Story 5 — Every alert says what to do (P2)

**Goal**: names carry severity, `backup-silent` and the tag marker; the runbook entry and pons contract exist (FR-006, FR-007, FR-012).

**Independent Test**: the name test passes; `docs/runbook.md` has `## backup-silent`.

### Tests for User Story 5

- [X] T025 [US5] In `stacks/prod/tests/prod.tftest.hcl`, add run `backup_names`: each check's heartbeat name equals data-model.md `Backup check.name` with its severity from data-model.md `Backup check.Severity` (e.g. `CRITICAL backup-silent prod mysql backup managed_by=terra env=prod stack=prod role=backup`), and its secret's `freeform_tags` include `role = "backup"`. Done: `role=backup` is checked in the name's tag marker; the secret's tags come from the same `tags` input (module test).

### Implementation for User Story 5

- [X] T026 [US5] Confirm the severities in `local.backup_heartbeats` match data-model.md (CRITICAL for `mysql_prod` and `postgres_prod`, WARNING for the rest). T025 passes.
- [X] T027 [P] [US5] Add `## backup-silent` to `docs/runbook.md`, after `## monitoring-silent`, with the parts in contracts/prod-and-bootstrap.md "Runbook entry": Alert, Means (table of the six jobs with cadence, alert after, pons job and R2 store), Do (five checks), Switch on, Maintenance, Rotate (FR-007).
- [X] T028 [P] [US5] Create `docs/pons/backup-heartbeats.md` from contracts/pons-handover.md, in the style of `docs/pons/alert-mail.md` (FR-012).

**Checkpoint**: every alert names its instructions.

---

## Phase 8: User Story 6 — Tests prove the settings (P2)

**Goal**: the full suite runs without credentials and each guard fails when broken (FR-014).

- [X] T029 [US6] Run `scripts/run-tests.sh` with no cloud credentials; all runs pass.
- [X] T030 [US6] Mutation check: change the nightly alert-after to 104400, the `restore_drill` period to 2592000, `mysql_prod`'s severity to WARNING, the `enabled` wiring to `true`, and add an output of `module.backup_heartbeat`. Confirm T012, T014, T025, T016 and T022's guard fail in turn, then revert each. Note the results in the PR 2 body. Done: each of the five mutations failed its test (`backup_nightly_timing`, `backup_weekly_monthly_timing`, `backup_names`, `backup_paused_by_default` + `backup_switch_on_one`, the address guard); each reverted.

**Checkpoint**: FR-002, FR-004, FR-005, FR-006 and FR-009 each guarded.

---

## Phase 9: Polish, PR 2 and owner steps

- [X] T031 [P] Regenerate `modules/heartbeat/README.md` and `stacks/prod/README.md` with `terraform-docs markdown table --output-file README.md <dir>`; in the module README's top section, note it serves both the monitoring heartbeat (spec 009) and the backup checks (spec 013).
- [X] T032 [P] Update `terra Infrastructure Repository Build Guide.md`: the vault-secrets list (six names), the Better Stack row (six paused backup checks, 7 of 10), the handover table (`backup_heartbeat_secret_ids`), the pons follow-ups line (backup jobs signal their checks; `docs/pons/backup-heartbeats.md`), the "terra after pons" line (switch on each backup check), and the build order (brief 13).
- [X] T033 [P] Update `CLAUDE.md` "Current state": spec 013 in code (`stacks/prod/backup-heartbeats.tf`, six paused checks, `backup_heartbeats_enabled`, secrets `pons-betterstack-*`, output `backup_heartbeat_secret_ids`, allowance precondition at 10); owner steps (PR 1/PR 2 applies, proofs, switch-ons); linked pons work (backup jobs signal on success, `docs/pons/backup-heartbeats.md`). The existing rule ("A `pons-*` secret added to `pons_secret_names` also goes in `pons_prod_secrets`") needs no change.
- [X] T034 [P] Create `docs/proofs/0013-backup-heartbeats.md` in the format of `docs/proofs/0009-monitoring-heartbeat.md`: part 1 rows for quickstart §2.1–2.6, part 2 rows for quickstart §3.1–3.3; Result columns empty.
- [X] T035 Run `pre-commit run --all-files` and `scripts/run-tests.sh`; open PR 2, titled "Add paused outside checks for the six backup jobs (no spend)". Body: expected counts `12 to add, 0 to change, 0 to destroy` (confirm on `plan.yml`'s comment, and that no address appears in its plan text); cost 0 USD (7 of 10 free heartbeats, free vault secrets); uat test not required; rollback is a revert with `allow-destroy`; linked pons work (`docs/pons/backup-heartbeats.md`); the T030 results. Done: PR opened at the owner's request without the local lint and full-suite rerun (the lint run was stopped for low memory); prod and module suites, the address guard and `terraform validate` passed locally; CI runs fmt, validate, tflint, trivy, terraform-docs and the tests.
- [X] T036 (owner) Merge PR 2 after T011 and apply prod with `12/0/0`. If the API refuses the drill's 2678400 s period (research R1 **verify**), the apply fails: stop, revisit the spec, do not merge a workaround. Done 2026-12-15 with the owner's go-ahead: #86 merged as `2ecfe3f`, `apply.yml` run 49539035146, 12/0/0; the 31-day period was accepted.
- [ ] T037 (owner) Run quickstart §2.2–2.6 and fill in part 1 of `docs/proofs/0013-backup-heartbeats.md`; record the R9 **verify** answer (paused checks record signals) in research.md R9 and, if spec 009's row 4 is still open, in `docs/proofs/0009-monitoring-heartbeat.md` too. Commit by PR: "Record the backup heartbeat proofs (no live change)".

---

## Phase 10: Switch-ons — one per job, after its linked pons change signals

- [ ] T038 (owner) For the job: confirm its check shows a recorded signal, or pons reports HTTP 200 from the job's call (research R9 fallback).
- [ ] T039 [US3] On a branch from `main`, set that key to `true` in `backup_heartbeats_enabled`'s default in `stacks/prod/variables.tf`. Plan: `0 to add, 1 to change, 0 to destroy`, only `paused` changing. PR title: "Switch on the outside check for the <job> backup (no spend)".
- [ ] T040 (owner) Merge and apply with `0/1/0`. For the first switch-on (a staging check), run quickstart §3 and fill in part 2 of the proof. Update `CLAUDE.md` "Current state" with which checks are on.

---

## Dependencies & Execution Order

- **Phase 1** → all PR 2 phases.
- **Phase 2 (PR 1)** is independent of PR 2's code; T011 (its apply) must happen before T036.
- **US1 (Phase 3)** → US2 (same map), and US3/US4/US5 need at least one row.
- **US3, US4, US5** can proceed in parallel after US2 (different test runs; T023/T024 and T027/T028 touch different files).
- **US6 (Phase 8)** after US1–US5. **Phase 9** after Phase 8. **Phase 10** after T037 and each linked pons change.

## Parallel Examples

- PR 1 (T006–T010) alongside Phases 1, 3 and 4 of PR 2.
- Tests: T016, T017, T018 together; T020, T021, T022 together.
- Docs: T027 and T028; then T031, T032, T033, T034 together.

## Implementation Strategy

- **MVP**: Phases 1–3 plus US3 (Phase 5): the four nightly checks, all paused. Never ship a check unpaused: with no job signalling it alerts within 30 h and keeps alerting.
- **Then**: US2 and US4 complete PR 2's content; US5 and US6 complete its review quality. US3's real step is Phase 10, one job at a time.
- One stack per PR: bootstrap, prod, then small prod switch-ons.
