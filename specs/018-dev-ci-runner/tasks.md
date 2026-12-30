# Tasks: Dev Runs fabrica's Checks

**Input**: Design documents from `specs/018-dev-ci-runner/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: no automated tests requested; each story ends with its walkthrough from quickstart.md.

## Phase 1: Setup

- [X] T001 Confirm the wording in `specs/018-dev-ci-runner/contracts/` covers FR-001 to FR-016 of `specs/018-dev-ci-runner/spec.md`

## Phase 2: Foundational

None: the stories edit different documents.

## Phase 3: User Story 1 - pons can build the runner from the contract (P1) 🎯 MVP

**Goal**: dev's contract allows the runner and names its walls.

**Independent Test**: quickstart.md steps 1 and 4.

- [X] T002 [US1] Replace the `auth: none` paragraph in `docs/pons/dev-role.md` with the one in `contracts/dev-role.md`
- [X] T003 [US1] Add the section "The CI runner for fabrica" to `docs/pons/dev-role.md` from `contracts/dev-role.md`, with `Runner.repository`, `Runner.server`, `Runner.user`, `Runner.memory` and `Runner.network` and walls W1 to W7 as defined in `data-model.md`
- [X] T004 [US1] Walk pons brief 10 and the walls through `docs/pons/dev-role.md`

## Phase 4: User Story 2 - No credential that can push or publish reaches dev (P1)

**Goal**: one list of what the runner may hold.

**Independent Test**: quickstart.md step 2.

- [X] T005 [P] [US2] Add the section "The CI runner on dev" to `docs/pons/credentials.md` from `contracts/credentials.md`, with every row of the Credential table in `data-model.md`
- [X] T006 [US2] Classify every row of the Credential table in `data-model.md` using `docs/pons/credentials.md`

## Phase 5: User Story 3 - fabrica knows which jobs may use the runner (P2)

**Goal**: one short note for fabrica.

**Independent Test**: quickstart.md step 3.

- [X] T007 [P] [US3] Create `docs/fabrica/ci-runner.md` from `contracts/fabrica-ci-runner.md`, with every row of the Job table in `data-model.md`
- [X] T008 [US3] Sort the five sample jobs using `docs/fabrica/ci-runner.md` alone

## Phase 6: Polish

- [X] T009 [P] Name a CI job in the dev bullets of `server-cpu` and `server-memory` in `docs/runbook.md` (FR-017)
- [X] T010 [P] Record spec 018 in `CLAUDE.md` and in item 11 of `terra Infrastructure Repository Build Guide.md`
- [X] T011 Check relative links, `pre-commit run --all-files`, `scripts/run-tests.sh`, and that only Markdown changed (FR-018; quickstart.md steps 5 to 7)

## Dependencies & Execution Order

T001 first. Then the three stories in any order: they edit different files, but link to each other, so T011
runs last. T002 and T003 edit one file, in order.

**Parallel**: T003, T005 and T007; then T009 and T010.

## Implementation Strategy

All in one pull request: dev's contract links to the other two, so User Story 1 alone would ship with broken
links.

## Notes

- 2026-12-30, T011: 32 Terraform suites and 24 script tests passed. The text, fmt, validate and tflint hooks
  passed. trivy is not installed on the laptop, so CI runs it on the pull request. terraform-docs rewrote
  READMEs only from an older provider cached on the laptop; those edits were discarded.
