---

description: "Task list for spec 012, alert mail"
---

# Tasks: Alert Mail

**Input**: Design documents from `specs/012-alert-mail/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Requested by the spec (FR-018, FR-019). Test tasks come before the code they cover and must
fail first.

**Organization**: by user story, in the order of the four pull requests of research R10. That order puts US2
and US5 before US1: the sender must exist before anything can send, and the alarms before anything does.
Steps marked `(owner)` use real keys, accounts or resources; an agent never runs them. Every apply needs the
owner's go-ahead for that apply.

| Pull request | Root | Phases |
|---|---|---|
| PR 1 | `bootstrap` | 1, 2 |
| PR 2 | `global` | 3 (US2) |
| PR 3 | `prod` | 4 (US5) |
| PR 4 | `bootstrap` | 5 (US3), 6 (US4), 7 (US1), 8 (US6) |
| PR 5 | none | 9, the proof record |

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: the user story from spec.md (US1–US6)

---

## Phase 1: Setup

- [X] T001 Create branch `012-alert-mail-1-bootstrap-rights` from `main`, carrying `specs/012-alert-mail/`
- [X] T002 Create `docs/proofs/0012-alert-mail.md` with empty result tables for the applies and the 12 proofs of `specs/012-alert-mail/quickstart.md`, a before/after table for existing mail, and one row for each of V1–V7 in research.md

---

## Phase 2: Foundational (PR 1, blocks every story)

**Purpose**: the pipeline may manage mail resources, and no workflow log can print a password (research R5, R6).

- [X] T003 In `bootstrap/tests/invariants.tftest.hcl`, add failing runs: `terraform-identity` manages and `terraform-identity-plan` reads `credentials` in the tenancy; `terraform-ci` manages and `terraform-ci-plan` reads `email-family` in `ai:prod`; no identity holds an email right in `ai:dev` or `ai:uat`
- [X] T004 [P] Write `scripts/tests/alert-mail.test.sh`, failing at first: every `terraform … plan` step in `.github/workflows/plan.yml` and `.github/workflows/apply.yml` is piped through `scripts/plan-comment.sh --redact-only` with `pipefail` set; a sample plan that removes a credential comes out of the filter with no part of its password, also when the password contains an escaped quote or backslash or is shown as `"old" -> "new"`; the counts line passes through unchanged
- [X] T005 Add the four statements of research R5 to `bootstrap/identities.tf`, the two email ones outside `everyday_families`; T003 passes
- [X] T006 [P] Correct the pattern in `scripts/plan-comment.sh` as in research R6, then pipe the raw plan step through the filter in `.github/workflows/plan.yml` and `.github/workflows/apply.yml`, keeping a failed plan a failed step; T004 passes
- [X] T007 Run `scripts/run-tests.sh` and `pre-commit run --all-files`; open PR 1 "Let the pipeline manage alert mail and hide passwords in plan logs (no spend)", with the expected counts 0 add, 4 change, 0 destroy
- [X] T008 (owner) Merge PR 1 and apply `bootstrap`; record the run in `docs/proofs/0012-alert-mail.md` and confirm that its plan log still shows the plan and its counts through the filter (this plan prints no credential; proof 11 shows a real redaction)

**Checkpoint**: no new resource exists; the rights and the filter do.

---

## Phase 3: User Story 2 - The domain's existing mail is untouched (Priority: P1) — PR 2

**Goal**: the sending subdomain and its records exist, and nothing that was there has changed.

**Independent Test**: the global plan shows 6 to add and nothing else; existing mail records resolve as before,
and an outside message still arrives.

### Tests for User Story 2

- [X] T009 [P] [US2] On a new branch `012-alert-mail-2-sender` from `main` after PR 1 is merged, write `modules/alert-mail/tests/alert_mail.tftest.hcl`: exactly three records, with fixed keys, and the names, types and contents of data-model.md `Sending domain.records`; DMARC rejects; no MX; a trailing dot on the DKIM value is removed; the zone itself is refused as the domain (data-model.md `Sending domain.name`); a sender on another domain is refused (data-model.md `Sender.address`)
- [X] T010 [P] [US2] In `stacks/global/tests/global.tftest.hcl`, add a failing run: the zone's records equal the existing ones, unchanged, plus the module's three; and there is one sender

### Implementation for User Story 2

- [X] T011 [US2] Create `modules/alert-mail/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `README.md`): the sending domain, DKIM key and one sender, tagged; typed and validated inputs for data-model.md `Sending domain.name`, data-model.md `Sending domain.DKIM selector` and data-model.md `Sender.address`; outputs `dns_records` (data-model.md `Sending domain.records`), `sender` and `email_domain_id`; T009 passes
- [X] T012 [US2] Create `stacks/global/alert-mail.tf`: find `ai/prod` by name as `uat.tf` finds `ai/uat`, and call the module with the values of research R3
- [X] T013 [US2] In `stacks/global/domains.tf`, merge `dns_records` into the records of `appliedintelligent.com` at the `module.dns` call, leaving `local.domains` and `imports.tf` alone; T010 passes
- [X] T014 [US2] Regenerate `stacks/global/README.md` and `modules/alert-mail/README.md`; run `scripts/run-tests.sh` and `pre-commit run --all-files`; open PR 2 "Add the alerts subdomain and its sender address (0 USD)"; confirm the posted plan reads 6 add, 0 change, 0 destroy
- [ ] T015 [US2] (owner) Before the apply, record the existing mail records and the arrival of an outside message in `docs/proofs/0012-alert-mail.md` (quickstart step 2)
- [ ] T016 [US2] (owner) Merge PR 2 and apply `global`; wait until DKIM is active; record V1 and V2 in `docs/proofs/0012-alert-mail.md`, using their fallbacks in research.md if needed
- [ ] T017 [US2] (owner) Repeat T015 after the apply and record that the answers are identical and the message arrived (SC-002) in `docs/proofs/0012-alert-mail.md`

**Checkpoint**: the sender exists; nobody can use it yet; existing mail is proved unchanged.

---

## Phase 4: User Story 5 - The owner is told when alert mail is at risk (Priority: P2) — PR 3

**Goal**: six alarms wait on the existing alarm route before the first email is sent.

**Independent Test**: the prod plan adds 6 alarms and nothing else; after T041, crossing the limit gives one warning.

### Tests for User Story 5

- [ ] T018 [P] [US5] On a new branch `012-alert-mail-3-alarms` from `main` after PR 1 is merged, write `modules/mail-alarms/tests/mail_alarms.tftest.hcl`: the six queries of research R7; each alarm follows data-model.md `Alarm.severity`, data-model.md `Alarm.runbook` and data-model.md `Alarm.destination`; values outside data-model.md `Alarm.volume limit` are refused
- [ ] T019 [P] [US5] In the test suite under `stacks/prod/tests/`, add a failing run: six mail alarms, all sent to the `prod-alerts` topic

### Implementation for User Story 5

- [ ] T020 [US5] Create `modules/mail-alarms/` (`versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, `README.md`) from one map of alarms, setting data-model.md `Alarm.severity`, data-model.md `Alarm.runbook` and data-model.md `Alarm.destination`, and validating data-model.md `Alarm.volume limit`; T018 passes
- [ ] T021 [US5] Create `stacks/prod/alert-mail.tf` calling the module with `module.alerts.topic_id`; T019 passes
- [ ] T022 [P] [US5] Add `alert-mail-volume` and `alert-mail-undelivered` to `docs/runbook.md`: meaning, first checks, lifting a block on the owner's address, a warning never to mark an alert as spam, and how to check volume and delivery by hand (FR-015, FR-016)
- [ ] T023 [US5] Regenerate `stacks/prod/README.md`; run `scripts/run-tests.sh` and `pre-commit run --all-files`; open PR 3 "Add alarms for alert mail volume and delivery (0 USD)"; confirm the posted plan reads 6 add, 0 change, 0 destroy
- [ ] T024 [US5] (owner) Merge PR 3 and apply `prod`; confirm that all six alarms exist and are OK; record V5 in `docs/proofs/0012-alert-mail.md`

**Checkpoint**: monitoring of the mail service is in place before it can be used.

---

## Phase 5: User Story 3 - A leaked credential can do almost nothing (Priority: P1) — PR 4

**Goal**: an identity whose only power is sending from the one address.

**Independent Test**: plan-only tests show one statement and one credential type; after T040, every other sender is refused.

### Tests for User Story 3

- [ ] T025 [P] [US3] On a new branch `012-alert-mail-4-credential` from `main` after PRs 2 and 3 are merged, in `modules/ci-identity/tests/ci_identity.tftest.hcl`, add failing runs: SMTP is off by default; with labels, SMTP is the only type on (data-model.md `Sending identity.credential types`); lists that break data-model.md `Credential labels.count` or data-model.md `Credential labels.label` are refused; the secret carries the credential of data-model.md `Credential labels.delivered`
- [ ] T026 [P] [US3] In `bootstrap/tests/invariants.tftest.hcl`, add failing runs: `alert-mail` holds exactly the statement of research R4 (data-model.md `Sending identity.rights`) and no API or S3 key; every other identity has SMTP off

### Implementation for User Story 3

- [ ] T027 [US3] Extend `modules/ci-identity/variables.tf`, `main.tf` and `outputs.tf` with `smtp_credentials` and `smtp_secret`: one credential per label (data-model.md `Sending identity.credentials`), validation for data-model.md `Credential labels.count` and data-model.md `Credential labels.label`, the secret fed from data-model.md `Credential labels.delivered`, the capability on only with labels (data-model.md `Sending identity.credential types`), the secret's content in `sensitive()`, and the credentials in the `keys` output with their rotate-by dates; T025 passes
- [ ] T028 [US3] Add `alert-mail` (data-model.md `Sending identity.name`) with its one statement (data-model.md `Sending identity.rights`) to `bootstrap/identities.tf`, `alert_mail_credentials` (default `["1"]`) and `alert_mail_sender` to `bootstrap/variables.tf`, and its holder to `key_consumers` in `bootstrap/outputs.tf`; T026 passes

**Checkpoint**: the plan adds one identity that can only send.

---

## Phase 6: User Story 4 - pons receives the credential through the production vault only (Priority: P1) — PR 4

**Goal**: one secret, one reader.

**Independent Test**: `scripts/scope-proof.sh pons` is allowed to read it and `pons-uat-dev` is refused.

### Tests for User Story 4

- [ ] T029 [P] [US4] In `bootstrap/tests/invariants.tftest.hcl`, add a failing run: `pons` may read `pons-alert-mail-smtp`; `pons-uat-dev` and every server identity may not
- [ ] T030 [P] [US4] Extend `scripts/tests/alert-mail.test.sh`: no output block in `bootstrap/`, `modules/` or `stacks/` carries a password or a whole mail credential; the sender address is the same in `bootstrap/variables.tf` and `stacks/global/alert-mail.tf`

### Implementation for User Story 4

- [ ] T031 [US4] In `bootstrap/identities.tf`, write the secret `pons-alert-mail-smtp` to the prod vault with the fields of data-model.md `Secret pons-alert-mail-smtp.host`, `.port`, `.username`, `.password` and `.from`; add its name to `pons_secret_names` in `bootstrap/variables.tf` and its id to `pons_secret_ids` in `bootstrap/outputs.tf`; T029 and T030 pass
- [ ] T032 [P] [US4] Add `pons-alert-mail-smtp` to `pons_prod_secrets` in `scripts/scope-proof.sh`; `scripts/tests/scope-proof-pons.test.sh` passes
- [ ] T033 [P] [US4] Create `docs/pons/alert-mail.md` from `specs/012-alert-mail/contracts/alert-mail-secret.md`
- [ ] T034 [P] [US4] Amend `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md` (new secret, writer, reader) and `specs/001-bootstrap-change-pipeline/data-model.md` (SMTP stays off for every identity except `alert-mail`)

**Checkpoint**: the handover is complete on paper and in tests.

---

## Phase 7: User Story 1 - An alert reaches the owner's inbox (Priority: P1) 🎯 MVP — PR 4

**Goal**: a test alert from a production server lands in the inbox and passes all three checks.

**Independent Test**: `scripts/alert-mail-proof.sh`, then read the messages' headers.

### Tests for User Story 1

- [ ] T035 [P] [US1] Extend `scripts/tests/alert-mail.test.sh` with stub `oci` and `ssh` commands for `scripts/alert-mail-proof.sh`: passes on designed behaviour; fails if another sender or a wrong password is accepted; with `SECRET_STAGE=PREVIOUS`, fails if the old credential works; the password never appears in output, arguments or files

### Implementation for User Story 1

- [ ] T036 [US1] Write `scripts/alert-mail-proof.sh` as designed in research R11, executable, with LF line endings; T035 passes

**Checkpoint**: everything needed for the first email is written. It ships with Phase 8 in PR 4.

---

## Phase 8: User Story 6 - The credential can be rotated by following written steps (Priority: P2) — PR 4

**Goal**: routine rotation with an overlap and no code change; fast withdrawal after a leak.

**Independent Test**: follow the runbook once from start to finish.

- [ ] T037 [US6] Pass `TF_VAR_alert_mail_credentials` from the repository variable `ALERT_MAIL_CREDENTIALS`, falling back to `["1"]`, in `.github/workflows/plan.yml` and `.github/workflows/apply.yml`; describe the variable in `docs/github-settings.md`; add `alert-mail-rotate` from `specs/012-alert-mail/contracts/rotation.md` and `alert-mail-missing` (alerts that stop arriving) to `docs/runbook.md`; add the credential to the "Rotating keys" table in `README.md`
- [ ] T038 [US6] Regenerate `bootstrap/README.md` and `modules/ci-identity/README.md`; run `scripts/run-tests.sh` and `pre-commit run --all-files`; open PR 4 "Add the alert mail credential for pons (0 USD)"; confirm the posted plan reads 7 add, 1 change, 0 destroy
- [ ] T039 [US1] (owner) Merge PR 4 and apply `bootstrap`; record V3 and V4 in `docs/proofs/0012-alert-mail.md`
- [ ] T040 [US1] (owner) Run `scripts/alert-mail-proof.sh` and quickstart proofs 1, 2 and 12; record results and the three header checks in `docs/proofs/0012-alert-mail.md` (SC-001, SC-003)
- [ ] T041 [US5] (owner) Run quickstart proofs 7 to 9; proof 8 is required, by either of its two ways; record V6 in `docs/proofs/0012-alert-mail.md`
- [ ] T042 [US4] (owner) Run quickstart proofs 4 and 5; record them in `docs/proofs/0012-alert-mail.md` (SC-004)
- [ ] T043 [US3] (owner) Run quickstart proof 6; record it in `docs/proofs/0012-alert-mail.md` (SC-003)
- [ ] T044 [US6] (owner) Do one routine rotation from `docs/runbook.md` alone, including the refusal of the old credential; then run quickstart proof 11 over every run, including the one that removed the credential; record the time taken and the search in `docs/proofs/0012-alert-mail.md` (SC-005, SC-007)

**Checkpoint**: every story is proved.

---

## Phase 9: Polish — PR 5

- [ ] T045 On a new branch `012-alert-mail-5-proofs` from `main`, update `CLAUDE.md` (spec 012 status, open owner steps, linked pons work) and `terra Infrastructure Repository Build Guide.md` (sender, records, alarms, secret)
- [ ] T046 Check `docs/proofs/0012-alert-mail.md` for passwords, the owner's address and empty rows; mark finished tasks in `specs/012-alert-mail/tasks.md`; open PR 5 "Record the proofs of alert mail (no live change)"
- [ ] T047 (owner) Confirm that the next weekly drift check is clean and, on the first invoice with mail on it, that the cost is 0 USD (V7); record both in `docs/proofs/0012-alert-mail.md`
- [ ] T048 (owner) Open the linked pons work from `docs/pons/alert-mail.md`: read the secret, group alerts, send a regular test alert, report failed sending another way

---

## Dependencies

```text
Phase 1 → Phase 2 (PR 1 applied)
            ├─> Phase 3 US2 (PR 2 applied) ─┐
            └─> Phase 4 US5 (PR 3 applied) ─┴─> PR 4: US3 → US4 → US1 → US6 ─> proofs T040–T044 ─> Phase 9
```

- **US2 and US5** depend only on PR 1 and can be written side by side.
- **US3 → US4**: the secret needs the credential.
- **US1** can be proved only once US2, US3 and US4 are applied; its script can be written earlier.
- **PR 4 is applied after PR 2 and PR 3**, so no mail can be sent without the sender or the alarms.
- **T041 before T044**: the rotation sends mail too and would confuse the volume count.

## Parallel Examples

- **Phase 2**: T003 with T004, then T005 with T006.
- **US2**: T009 with T010.
- **US5**: T018 with T019; T022 at any time.
- **US3**: T025 with T026.
- **US4**: T029 with T030; then T032, T033 and T034 together.
- **US1**: T035 at any time after T030 (same file).
- **Across stories**: all of Phase 3 with all of Phase 4, up to their applies.

Tasks in the same file are never run together: T003, T026 and T029 share `bootstrap/tests/invariants.tftest.hcl`;
T004, T030 and T035 share `scripts/tests/alert-mail.test.sh`; T022 and T037 share `docs/runbook.md`.

## Implementation Strategy

**MVP**: Phases 1 to 7 with T037 to T040, that is, PRs 1 to 4 and the first test alert. US1 cannot be
delivered alone: an email needs the sender (US2), the credential (US3) and the secret (US4), and the
constitution requires the alarms (US5).

1. PR 1, apply. Nothing visible changes.
2. PRs 2 and 3, each applied and checked before the next.
3. PR 4, apply, first test alert: from here pons can start.
4. Remaining proofs and the rotation, then PR 5.

**Stop and ask the owner** if any plan differs from its expected counts, if PR 2's plan changes or destroys
anything, or if a fallback in research.md does not work.
