---

description: "Task list for the global stack: budget, domain adoption and drift check"
---

# Tasks: Global Stack — Budget, Domain Adoption and Drift Check

**Input**: Design documents from `specs/002-global-budget-domains/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Included. The constitution requires every module to be covered by plan-and-mock tests
(`terraform test`, `command = plan`, mock providers), and plan.md R10 lists them. Test tasks come
first in each story and must fail before their implementation exists.

**Organization**: Tasks are grouped by user story. Delivery is four PRs in order (plan.md
Structure Decision): PR 1 = Phase 2; PR 2 = US1 + US4 workflow; PR 3 = US2; PR 4 = US3. Each PR is
applied by the owner and verified before the next opens.

**Agent rule**: tasks marked **(owner)** apply, import or touch the dashboard and are done by the
owner only, through `apply.yml` on `main` with the reviewed counts. Agents run `plan`, tests and
checks, and never apply (CLAUDE.md, constitution Agent Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (US1–US4)
- Paths are repository-relative

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Skeleton for the new root and modules

**Ships in PR 2, not PR 1**: a `stacks/global` root in PR 1 would make the PR plan job plan it before
T016 has put its secrets in place, and fail. PR 1 is Phase 2 only.

- [ ] T001 Create the directory skeleton: stacks/global/tests/, modules/budget/tests/, modules/dns/tests/, modules/domains/tests/, docs/proofs/0002-global-adoption/ (`.gitkeep` where empty) — PR 2 created stacks/global/tests/ and modules/budget/tests/; modules/dns/ and modules/domains/ come with PR 3
- [ ] T002 [P] Create stacks/global/versions.tf: `required_version = "~> 1.15.0"`; providers `oracle/oci ~> 9.15`, `cloudflare/cloudflare ~> 5.30`, `hashicorp/http ~> 3.5` (research.md R1); and `versions.tf` with the same pins (no provider blocks) in modules/budget/, modules/dns/, modules/domains/ (each only the providers it uses) — PR 2 pins only `oracle/oci` (no Cloudflare resource yet, so no provider whose secrets might be missing); cloudflare and http are added with PR 3
- [X] T003 [P] Create stacks/global/backend.tf: `backend "oci"` with `bucket = "terraform-state"`, `key = "stacks/global/terraform.tfstate"` only; namespace/region/profile stay partial config, as bootstrap/backend.tf
- [ ] T004 [P] Create stacks/global/providers.tf: `provider "oci"` (`region = var.region`, `config_file_profile = var.oci_profile`), `provider "cloudflare" {}` (token from `CLOUDFLARE_API_TOKEN`), `provider "http" {}`; comment which environment holds which token (contracts/ci-workflows.md) — PR 2 configures only `provider "oci"`; cloudflare and http are added with PR 3
- [ ] T005 [P] Create stacks/global/variables.tf: `tenancy_ocid`, `region`, `oci_profile`, `cloudflare_account_id` (32 hex), `alert_email` (sensitive, email regex as bootstrap/variables.tf), `cloudflare_read_token` (sensitive, non-empty); every variable typed, described, validated — PR 2 declares `tenancy_ocid`, `region`, `oci_profile`, `alert_email`; `cloudflare_account_id` and `cloudflare_read_token` come with PR 3
- [X] T006 Add `stacks/global/versions.tf` and `modules/{budget,dns,domains}/versions.tf` to the `push.paths` of .github/workflows/lock-providers.yml and make it lock `stacks/global` too; generate stacks/global/.terraform.lock.hcl with `terraform providers lock -platform=linux_arm64 -platform=linux_amd64` and commit it

---

## Phase 2: Foundational (Blocking Prerequisites) — PR 1

**Purpose**: Credentials and pipeline changes every story needs (research.md R6, R8; contracts/ci-workflows.md)

**⚠️ CRITICAL**: No global plan can run in CI until T007–T014 are merged, the first inventory is taken (T015) and the bootstrap change is applied (T016)

- [X] T007 [P] Update scripts/plan-comment.sh: counts become `N to import, N to add, N to change, N to destroy` (`0 to import` when the plan line has no import part; all four 0 on `No changes.`); write the same line to `$GITHUB_OUTPUT` `counts`; redaction unchanged (contracts/ci-workflows.md `plan-comment.sh`)
- [X] T008 Update .github/workflows/apply.yml: `root` options `[bootstrap, global]`; `reviewed_plan` must match the four-number pattern (refuse a three-number value with an error naming the format); compare all four numbers with the fresh plan; add env `TF_VAR_cloudflare_read_token: ${{ secrets.CLOUDFLARE_READ_TOKEN }}`; keep the replace-address guard bootstrap-only (depends on T007)
- [X] T009 [P] Update .github/workflows/plan.yml: add env `TF_VAR_cloudflare_read_token: ${{ secrets.CLOUDFLARE_READ_TOKEN }}`; no other logic change
- [X] T010 [P] Update scripts/run-tests.sh to also discover `stacks/*/tests/*.tftest.hcl` roots (same init + proxied `terraform test`)
- [X] T011 [P] Add the `global-plan` token in bootstrap/cloudflare.tf: zone `Zone Read`, `DNS Read`, `Zone Settings Read` on `com.cloudflare.api.account.zone.*` scoped to the account, plus account Registrar read (permission-group names resolved by the existing lookup; fix names if the bootstrap plan fails); add `"cloudflare:global-plan" = "GitHub environments everyday-plan and everyday-apply"` to `key_consumers` and a sensitive output `global_plan_cloudflare_token` in bootstrap/outputs.tf (research.md R6, FR-020)
- [X] T012 [P] Create scripts/cloudflare-inventory.sh (read-only, `curl` + `jq`, token only from `CLOUDFLARE_API_TOKEN`, never printed): every zone in the account with id/name/type/status, all DNS records (paged) with the fields of data-model.md Record, the two settings, the registrar settings (`null` if the domain is not at Cloudflare Registrar), and OCI budgets via `oci budgets budget list` when `--tenancy` is given; writes the JSON of data-model.md "Inventory" and prints the counts summary
- [X] T013 [P] Extend bootstrap/tests/invariants.tftest.hcl: the `global-plan` token holds only read permission groups and no write group; the everyday token gains no Registrar permission (FR-019)
- [X] T014 [P] Update docs/github-settings.md: new secrets per environment (contracts/ci-workflows.md "GitHub environment secrets"), `TF_VAR_EVERYDAY_ZONE_IDS` must list every zone in the inventory, and the `drift` label (create it once, colour red)
- [X] T015 **(owner)** Run scripts/cloudflare-inventory.sh with a temporary read-only Cloudflare token (Zone Read, DNS Read, Zone Settings Read, Registrar read; created by hand, deleted right after T016, both recorded in docs/proofs/0002-global-adoption/README.md) and `--tenancy`; set `TF_VAR_EVERYDAY_ZONE_IDS` in the identity environments to every zone id it lists, and note whether an OCI budget already exists (FR-005, FR-019) — done 2026-12-07: 1 zone, 21 records, no budget; domain registered at Spaceship (exception E3); temporary token deleted 2026-12-07
- [X] T016 **(owner)** Merge PR 1 after its bootstrap plan shows only the new token (plus the zone list from T015), start `apply.yml` with `root = bootstrap` and the reviewed counts, copy `global_plan_cloudflare_token` into `CLOUDFLARE_API_TOKEN` (everyday-plan) and `CLOUDFLARE_READ_TOKEN` (everyday-plan, everyday-apply), add `TF_VAR_CLOUDFLARE_ACCOUNT_ID` and `TF_VAR_ALERT_EMAIL` to both everyday environments, create the `drift` label

**Checkpoint**: CI can plan and apply `global` with the right credentials

---

## Phase 3: User Story 1 - The owner is warned by email before cloud spend surprises them (Priority: P1) 🎯 MVP — PR 2

**Goal**: A 20 USD tenancy budget with four email alerts (FR-001–FR-004)

**Independent Test**: Plan shows `0 to import, 5 to add, 0 to change, 0 to destroy`; after the apply the budget and four rules read back as data-model.md; a fresh plan shows no changes; the alert subscription is confirmed (quickstart.md §3)

### Tests for User Story 1

- [X] T017 [P] [US1] Write modules/budget/tests/budget.tftest.hcl with `mock_provider "oci"`, `command = plan`: one budget targeting the given tenancy with `MONTHLY` reset; exactly one alert rule per `alerts` entry with matching type/threshold/threshold_type; each `message` contains its severity and `docs/runbook.md#<runbook>`; amount ≤ 0, a 3- or 5-entry `alerts`, a bad enum and a bad email each fail via `expect_failures` (data-model.md Budget.amount_usd, Budget.target, Budget.reset_period, Budget.alerts, Budget.tags; Alert.type, Alert.threshold_type, Alert.threshold, Alert.severity, Alert.runbook, Alert.recipients)
- [X] T018 [P] [US1] Write stacks/global/tests/global.tftest.hcl (budget part) with mock `oci`, `cloudflare`, `http`, `command = plan`, no domains: exactly one budget, amount 20, the four alerts of data-model.md "Fixed set in global" with their severities and runbook anchors, tags `env = "shared"`, `stack = "global"`, `managed_by = "terra"`

### Implementation for User Story 1

- [X] T019 [US1] Create modules/budget/{variables.tf,main.tf,outputs.tf} per contracts/modules.md `modules/budget`: inputs `tenancy_ocid`, `name`, `amount_usd`, `alert_email`, `alerts`, `tags` with validations (data-model.md Budget.amount_usd, Budget.target, Budget.alerts, Budget.tags); `oci_budget_budget` in the tenancy with `target_type = "COMPARTMENT"`, `targets = [var.tenancy_ocid]`, `reset_period = "MONTHLY"` (data-model.md Budget.reset_period); one `oci_budget_alert_rule` per alert with `recipients = var.alert_email` and the message format of the contract; outputs `budget_id`, `alert_rule_ids` (data-model.md Alert.type, Alert.threshold_type, Alert.threshold, Alert.severity, Alert.runbook, Alert.recipients). No provider block (makes T017 pass)
- [X] T020 [US1] Generate modules/budget/README.md with terraform-docs (purpose paragraph + injected table)
- [X] T021 [US1] Create stacks/global/budget.tf calling `module "budget"` with `amount_usd = 20` and the four alerts of data-model.md "Fixed set in global"; tags `env = "shared"`, `stack = "global"`, `managed_by = "terra"` (makes T018 pass)
- [X] T022 [P] [US1] Create stacks/global/outputs.tf with `budget_id` (contracts/global-outputs.md)
- [X] T023 [P] [US1] Add runbook entries `budget-any-spend` (WARNING), `budget-half` (WARNING), `budget-exceeded` (CRITICAL), `budget-forecast` (WARNING) to docs/runbook.md: what each means, how to find the line item in Cost Analysis, and that an unexplained item is drift (constitution II); `budget-any-spend` also says to record the first alert email received in docs/proofs/0002-global-adoption/budget.md (SC-005)
- [X] T024 [US1] If T015 found an existing OCI budget, add `import` blocks for it and its rules in stacks/global/imports.tf instead of creating new ones, and adjust the expected counts — T015 found no OCI budget (listing empty, 2026-12-07): nothing to import
- [X] T025 [US1] Run `pre-commit run --all-files` and `scripts/run-tests.sh` locally; open PR 2 (titled for the real-world change, e.g. "Add 20 USD tenancy budget with four alerts"); confirm the posted plan reads `0 to import, 5 to add, 0 to change, 0 to destroy` and states the 0 USD monthly cost
- [ ] T026 **(owner)** [US1] Merge, apply with the reviewed counts, read back the budget and its four rules (amount, type, threshold, recipient) with the OCI CLI; run a fresh plan (no changes); record in docs/proofs/0002-global-adoption/budget.md, with a line to fill in when the first real alert email arrives (FR-004, SC-005)

**Checkpoint**: The budget the constitution requires before any server exists

---

## Phase 4: User Story 2 - Live domains come under code with zero changes (Priority: P1) — PR 3

**Goal**: Every zone, record, the two settings per zone and the registration settings under code with 0 add/change/destroy (FR-005–FR-011, FR-022)

**Independent Test**: The PR plan reads `<expected_imports> to import, 0 to add, 0 to change, 0 to destroy`; after the apply a fresh plan says `No changes.`; every record resolves as in the inventory; sites and email work (quickstart.md §4)

### Tests for User Story 2

- [X] T027 [P] [US2] Write modules/dns/tests/dns.tftest.hcl with mock `cloudflare` (mock_data `cloudflare_dns_records` returning a list), `command = plan`: one `cloudflare_zone` is planned and records are keyed as given (`prevent_destroy` itself is checked by review, since a plan test cannot exercise it); exactly two `cloudflare_zone_setting`s (`always_use_https`, `min_tls_version`); a live record not in `records` makes `terraform_data.unmanaged_guard` fail via `expect_failures`; the same record listed in `unmanaged_record_exceptions` passes; ttl outside 1/30–86400, an MX without priority, a bad setting value each fail (data-model.md Domain.settings.always_use_https, Domain.settings.min_tls_version, Domain.unmanaged_record_exceptions, Record.ttl, Record.priority)
- [X] T028 [P] [US2] Write modules/domains/tests/domains.tftest.hcl with mock `cloudflare` (`cloudflare_zones`) and mock `http` (registrar JSON bodies), `command = plan`: a live zone missing from `domains` fails; a registrar body whose `auto_renew`, `locked` or `privacy` differs fails and the error names domain and field; a non-success body fails; a domain in `registration_exceptions` is not checked; matching bodies pass (data-model.md Domain.name, Domain.registration; Registration.auto_renew, Registration.locked, Registration.privacy)
- [X] T029 [P] [US2] Extend stacks/global/tests/global.tftest.hcl with one sample domain: `module.dns` and `module.domains` receive it, outputs `zone_ids` and `domain_names` are keyed by domain name

### Implementation for User Story 2

- [X] T030 [P] [US2] Create modules/dns/{variables.tf,main.tf,outputs.tf} per contracts/modules.md `modules/dns`: inputs with validations (data-model.md Domain.name, Domain.zone_type, Domain.settings.always_use_https, Domain.settings.min_tls_version, Domain.records, Domain.unmanaged_record_exceptions; Record.name, Record.type, Record.content, Record.ttl, Record.proxied, Record.priority, Record.comment, Record.tags); `cloudflare_zone.this` with `account = { id = var.account_id }`, `name`, `type` and `lifecycle { prevent_destroy = true }` (research.md R11); `cloudflare_dns_record.this` `for_each = var.records` with `zone_id = cloudflare_zone.this.id`, passing `comment`/`tags`/`priority`/`data` exactly (null vs "" matters, research.md R2); `cloudflare_zone_setting.this` for the two settings; `data "cloudflare_dns_records"` with `max_items = var.max_live_records`; precondition on output `record_ids` (not `terraform_data`, which would add an object to the zero-change plan) comparing live keys `"<type> <name> <content>"` against configured keys plus exceptions, error listing the offenders (research.md R5); outputs `zone_id`, `name_servers`, `record_ids` (makes T027 pass)
- [X] T031 [P] [US2] Create modules/domains/{variables.tf,main.tf,outputs.tf} per contracts/modules.md `modules/domains`: `data "cloudflare_zones"` filtered by `account.id`; `data "http"` per domain with a registration (`for_each`), URL `https://api.cloudflare.com/client/v4/accounts/<account_id>/registrar/domains/<name>`, header `Authorization = "Bearer ${var.cloudflare_read_token}"`; preconditions for unmanaged zones and registrar mismatches, never interpolating the token into an error; output `domain_names` (data-model.md Domain.registration; Registration.auto_renew, Registration.locked, Registration.privacy; research.md R1, R5) (makes T028 pass)
- [X] T032 [P] [US2] Generate modules/dns/README.md and modules/domains/README.md with terraform-docs; the domains README states exception E1 (verify only, changes are a dashboard step + code update)
- [X] T033 [US2] Create stacks/global/domains.tf: `local.domains = merge(local.domain_<each>...)`; `module "dns"` `for_each = local.domains`; `module "domains"` once with `registration_exceptions`; add `zone_ids` and `domain_names` to stacks/global/outputs.tf (contracts/global-outputs.md) (makes T029 pass)
- [X] T034 **(owner)** (replaced: the PR 3 plan runs the unmanaged-zone and unmanaged-record guards live with the `global-plan` token; reference inventory stays inventory-t015.json, see the proof README) [US2] Re-run scripts/cloudflare-inventory.sh with the `global-plan` token immediately before opening PR 3 (if it finds a zone T015 missed, add it to `TF_VAR_EVERYDAY_ZONE_IDS` and re-apply bootstrap first); save docs/proofs/0002-global-adoption/inventory.json and write docs/proofs/0002-global-adoption/README.md with zones, records, settings and `expected_imports` (FR-005)
- [X] T035 [US2] From inventory.json write one stacks/global/domain_<name_with_underscores>.tf per zone with its locals: name, zone_id, zone_type, current settings, registration (or null + listed in `registration_exceptions` with reason), and every record under a readable stable key (data-model.md Domain.zone_id, Record.id, plus the Record fields as in T030). Values exactly as inventoried; nothing tidied (FR-006, FR-011)
- [X] T036 [US2] Create stacks/global/imports.tf: `for_each` import blocks to `module.dns[<domain>].cloudflare_zone.this` (id `<zone_id>`), `module.dns[<domain>].cloudflare_dns_record.this[<key>]` (id `<zone_id>/<record_id>`), and `module.dns[<domain>].cloudflare_zone_setting.this[<setting>]` (id `<zone_id>/<setting>`) (research.md R2, R3)
- [X] T037 [US2] Plan locally with read-only credentials (owner's laptop or the PR plan) and iterate on the domain_*.tf values only until the plan reads `<expected_imports> to import, 0 to add, 0 to change, 0 to destroy`; optionally draft attributes with `-generate-config-out` into a scratch file that is never committed (research.md R2). Any record that cannot be made exact goes to `unmanaged_record_exceptions` and a row in plan.md Complexity Tracking (data-model.md "Recorded exception")
- [X] T038 [US2] Open PR 3 ("Adopt <n> Cloudflare zones and <m> records without changes"); confirm the posted counts equal the README's `expected_imports` and 0/0/0 (FR-008); state 0 USD and "no live change"
- [ ] T039 **(owner)** [US2] Merge, apply with the reviewed four-number counts; run a fresh plan and save it as docs/proofs/0002-global-adoption/after-adoption-plan.txt (`No changes.`, FR-009); `dig` every record against the inventory, load every site, send and receive a test email per domain with MX; record results in docs/proofs/0002-global-adoption/README.md (SC-001–SC-003)

**Checkpoint**: All domains under code; later briefs can add records through `zone_ids`

---

## Phase 5: User Story 4 - Changes made outside code are caught within a week (Priority: P2) — PR 2 (workflow), proven after PR 3

**Goal**: Weekly read-only plan of `global` that opens/updates one `drift` issue and fails (FR-015–FR-018)

**Independent Test**: quickstart.md §5: clean run passes and touches no issue; a hand change and a hand-made record each fail the run and comment on the single open `drift` issue

### Implementation for User Story 4

- [X] T040 [US4] Create .github/workflows/drift.yml per contracts/ci-workflows.md `drift.yml`: cron `17 3 * * 1` + `workflow_dispatch`; matrix root `[global]`; environment `everyday-plan`; permissions `contents: read`, `issues: write`; concurrency `tfstate-<root>`; actions pinned by SHA as in plan.yml; same init and OCI credential steps as plan.yml; plan with `-detailed-exitcode -lock-timeout=5m -out=tfplan` capturing the exit code without failing the step
- [X] T041 [US4] In .github/workflows/drift.yml add the report step: exit 0 → done; exit 2 → body from `scripts/plan-comment.sh <root>`; exit 1 → body from the captured error text passed through the same redaction (factor the `sed` redaction in scripts/plan-comment.sh into a `--redact-only` mode used here); then `gh issue list --label drift --state open --limit 1` → `gh issue comment` or `gh issue create --title "Drift detected" --label drift`, body including root and run URL; finally `exit 1` (data-model.md Drift issue.label, Drift issue.title, Drift issue.state, Drift issue.comments); cleanup `if: always()` removes credentials and plan files
- [X] T042 [P] [US4] Add docs/runbook.md entry `drift` (severity CRITICAL — an incident): read the issue, find who changed what (Cloudflare audit log / OCI Audit), either revert by hand to the coded value or bring the change into code by PR, rerun `drift.yml`, close the issue with the cause; note that GitHub disables schedules after 60 days without activity and a missing weekly run is itself an incident (research.md R9)
- [X] T043 [P] [US4] Add docs/runbook.md entries `unmanaged-dns` (a hand-made zone or record blocks every global plan: adopt it by PR with an import, or record an exception) and `registrar-change` (exception E1: change in dashboard, update the domain's `registration` in the same PR, plan must be clean after)
- [X] T044 [US4] Ship T040–T043 in PR 2 with the budget (the workflow can only report once `global` exists; until PR 3 it plans the budget only)
- [ ] T045 **(owner)** [US4] After PR 3 is applied, run the quickstart.md §5 drill: clean dispatch; TTL hand change; second run updates the same issue; hand-made TXT record named as unmanaged; revert; clean run; close the issue. Record in docs/proofs/0002-global-adoption/drift.md (SC-006)

**Checkpoint**: Drift in global is an incident within 7 days

---

## Phase 6: User Story 3 - Secure transport is switched on in its own small change (Priority: P2) — PR 4

**Goal**: Always-HTTPS on and minimum TLS 1.2 on every adopted zone, and nothing else (FR-012–FR-014)

**Independent Test**: The plan changes only `cloudflare_zone_setting` addresses (two or fewer per zone); post-apply checks of quickstart.md §6 pass on every site and email works

### Implementation for User Story 3

- [ ] T046 [US3] Only after T039 (adoption applied, plan clean): in every stacks/global/domain_*.tf set `settings.always_use_https = "on"` and `settings.min_tls_version = "1.2"` (data-model.md Domain.settings.always_use_https, Domain.settings.min_tls_version); change nothing else
- [ ] T047 [US3] Open PR 4 ("Turn on always-HTTPS and minimum TLS 1.2 on all domains"); confirm the plan reads `0 to import, 0 to add, <k> to change, 0 to destroy` with only `cloudflare_zone_setting` addresses; the PR states the rollback: revert this PR and apply
- [ ] T048 **(owner)** [US3] Merge, apply with the reviewed counts; run the pre-apply TLS 1.1 control on one host, then per site the HTTP-redirect `curl` and the `openssl s_client` checks of quickstart.md §6 and send/receive a test email per domain with email; record in docs/proofs/0002-global-secure-transport.md (FR-014, SC-004). On any breakage revert PR 4 alone

**Checkpoint**: Every adopted site HTTPS-only with TLS ≥ 1.2

---

## Phase 7: Polish & Cross-Cutting Concerns

- [ ] T049 [P] Write stacks/global/README.md: what the stack owns, the four-PR order, how to adopt a new domain (inventory → domain file → import → zero-change plan), how to record an exception, outputs for other stacks
- [ ] T050 [P] Update "terra Infrastructure Repository Build Guide.md": `cloudflare_registrar_domain` is v4-only; registration settings are verified, not written (E1); `global` no longer lists compartments
- [ ] T051 [P] Update CLAUDE.md "Current state" and "Non-obvious rules" with: global stack exists; registration settings verified only; unmanaged records fail global plans; drift check covers global (prod to be added by its brief)
- [ ] T052 Run `pre-commit run --all-files`, `scripts/run-tests.sh`, `trivy config .` (no new HIGH/CRITICAL) and confirm every module README is current
- [ ] T053 Walk spec.md Success Criteria SC-001–SC-007 against the proofs and record the result in docs/proofs/0002-global-adoption/README.md

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies
- **Foundational (Phase 2)**: after Setup; T015 (first inventory) → T016 (owner apply of bootstrap) block every global plan in CI
- **US1 (Phase 3)**: after Phase 2
- **US2 (Phase 4)**: after US1 is applied (T026), because PR 3 builds on the stack PR 2 created
- **US4 (Phase 5)**: workflow ships with PR 2 (T044); its proof (T045) needs US2 applied
- **US3 (Phase 6)**: after US2 applied and a clean plan (T039), by design (FR-012)
- **Polish (Phase 7)**: after US3

### Story order

US1 → US2 → US4 proof → US3. US3 and US4 share priority P2; US4's drill runs first so drift
detection is proven before the only deliberate setting change.

### Within each story

Tests (must fail) → module → module README → stack wiring → local checks → PR → owner apply → proof.

---

## Parallel Example

```text
Phase 1:  T002, T003, T004, T005 together
Phase 2:  T007, T009, T010, T011, T012, T013, T014 together; then T008 (needs T007)
US1:      T017 + T018 together; then T019; T022 + T023 together
US2:      T027 + T028 + T029 together; T030 + T031 together; then T032, T033
US4:      T042 + T043 together, alongside T040/T041
```

---

## Implementation Strategy

### MVP (User Story 1)

Phases 1–3: the budget alone. It is the constitution's precondition for any server and is useful
on its own. Stop and validate with quickstart.md §3.

### Incremental delivery

1. PR 1 (Phase 2) → owner applies bootstrap and sets secrets
2. PR 2 (US1 + drift workflow) → budget live, drift check running weekly
3. PR 3 (US2) → domains adopted with zero changes; drift drill (T045)
4. PR 4 (US3) → secure transport, checked and recorded
5. Polish

Every PR is one real-world change; any breakage points to one PR.
