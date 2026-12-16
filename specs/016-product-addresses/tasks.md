---

description: "Task list for the product addresses: API and web app addresses for each product, production and staging"
---

# Tasks: Product Addresses — API and web app addresses for each product, production and staging

**Input**: Design documents from `specs/016-product-addresses/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 7, FR-014). Each story's test tasks
come first and must fail before their implementation exists. All are `terraform test` runs, plan
only, with mocks, plus one Bash test.

**Organization**: grouped by user story. Delivery is two PRs now and one switch-on later (research R13):

- **PR 1, global**: Phases 2–5. The products file and module, the web app projects, the deletion
  guard, the API names accepted as prod's, the clash check. Applied before PR 2's apply.
- **PR 2, prod**: Phases 6–10. The API routes, the paused monitor, the monitor budget, outputs, docs.
- **Trial (draft PR, never merged)**: Phase 8, after PR 2 merges.
- **PR 3, prod switch-on**: Phase 11. Only after fabrica's API serves `/health`.

**Agent rule**: tasks marked **(owner)** are done only by the owner: applies with the reviewed
counts, real deploys and curl checks, Better Stack checks, and recording proofs. Agents run `plan`,
tests and checks. They never apply, and never read `*.tfvars`, state, keys or secret contents
(CLAUDE.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: the user story (US1–US7) the task serves

---

## Phase 1: Setup

- [X] T001 Create branch `016-product-addresses-1-global` from `main` for PR 1, carrying the spec documents from `016-product-addresses` (`specs/016-product-addresses/`).
- [X] T002 Bring `modules/pages/` (main.tf, variables.tf, outputs.tf, versions.tf, README.md, tests/pages.tftest.hcl) unchanged from the local branch `008-global-sites-wip` with `git checkout 008-global-sites-wip -- modules/pages` (research R5). Run `terraform -chdir=modules/pages init -backend=false && terraform -chdir=modules/pages test`; it passes. Do not bring `stacks/global/sites.tf` or anything else from that branch.

---

## Phase 2: Foundational — products list, module and CI (PR 1)

**Purpose**: one validated entry derives every name, both stacks can read it, and a change to it
plans every stack that reads it (FR-001, FR-004; research R1–R3; contracts/stacks.md).

- [X] T003 [P] Write `modules/products/tests/products.tftest.hcl` (no providers). Runs:
  1. `lumen = {}` gives `web_apps` keys `lumen`, `lumen-staging` with hostnames under `appliedintelligent.com`; `api_routes` keys `lumen-api`, `lumen-api-staging`, each `{ service = "http://localhost:80", access = "public" }`; `api_hostnames` the two API hostnames; `api_monitors` only `lumen-api.appliedintelligent.com` with path `/health`, keyword `"status":"ok"`, runbook_entry `api-down`; `labels` the four labels.
  2. `api_health = { path = "/healthz", keyword = "ready" }` overrides both.
  3. `expect_failures` for invalid names per `data-model.md` Product entry.key: `Lumen`, `l`, `-x`, `x-`, a 31-character name, `x-api`, `x-staging`.
  4. `expect_failures` for `data-model.md` Product entry.api_health.path not starting with `/`, and Product entry.api_health.keyword empty.
  5. Two products `a` and `b` give eight distinct labels.
  Confirm the file fails (module missing).
- [X] T004 Create `modules/products/` (`variables.tf`, `outputs.tf`, `versions.tf` with `required_version = "~> 1.15.0"` and no providers, `main.tf` with locals) per contracts/stacks.md "modules/products": inputs `products` and `zone_name` with validations for `data-model.md` Product entry.key, Product entry.api_health.path, Product entry.api_health.keyword; outputs `web_apps`, `api_routes`, `api_hostnames`, `api_monitors`, `labels`, `products` per data-model.md "Derived names". Header comment: no resources, shared by global and prod (research R1). T003 passes.
- [X] T005 Generate `modules/products/README.md` with `terraform-docs markdown table --output-file README.md modules/products`.
- [X] T006 [P] Create `stacks/products.yaml` with the header comment and `lumen: {}` exactly as in contracts/stacks.md "stacks/products.yaml".
- [X] T007 [P] Write `scripts/tests/changed-roots.test.sh` in the style of `scripts/tests/uat-root.test.sh`: in a temporary git repo with stub `stacks/global/*.tf` and `stacks/prod/*.tf` that mention `products.yaml` and a `stacks/dev/main.tf` that does not, a commit changing only `stacks/products.yaml` makes `scripts/changed-roots.sh` print `["global","prod"]` (order as the script lists); a change to `stacks/dev/` alone prints `["dev"]`. Confirm it fails.
- [X] T008 In `scripts/changed-roots.sh`, mark a root affected when a changed file is `stacks/products.yaml` and any of the root's `.tf` files contains `products.yaml` (research R2); keep the rest of the script as is. T007 passes.
- [X] T009 [P] In `stacks/global/tests/global.tftest.hcl`, expect `records_owned_elsewhere` for the zone to also contain `"lumen-api.appliedintelligent.com" = "prod"` and `"lumen-api-staging.appliedintelligent.com" = "prod"` (research R4). Confirm it fails.
- [X] T010 In `stacks/global/variables.tf`, add `products_file` (string, default `"../products.yaml"`, validation: ends in `.yaml`; description: tests point it at fixtures, CI never sets it). Create `stacks/global/products.tf` with `module "products"` (`products = yamldecode(file("${path.module}/${var.products_file}"))`, `zone_name = "appliedintelligent.com"`). In `stacks/global/domains.tf`, pass `records_owned_elsewhere = merge(try(each.value.records_owned_elsewhere, {}), each.key == "appliedintelligent.com" ? { for h in module.products.api_hostnames : h => "prod" } : {})`. T009 passes.

**Checkpoint**: `scripts/run-tests.sh` passes; global's plan adds nothing yet.

---

## Phase 3: User Story 2 — The web app is served from its own project at each address (Priority: P1) — PR 1

**Goal**: projects `lumen` and `lumen-staging`, upload-only, each with its custom domain and proxied
CNAME (FR-003; research R5).

**Independent Test**: the global plan adds 2 projects, 2 domains and 2 CNAMEs; after the apply, test
pages with distinct markers appear only at their own address (quickstart P4).

### Tests for User Story 2

- [X] T011 [US2] Create `stacks/global/tests/fixtures/products-two.yaml` (`lumen: {}` and `demo: {}`). In `stacks/global/tests/global.tftest.hcl` add a `cloudflare_pages_project` mock (`subdomain = "mock.pages.dev"`) and `cloudflare_pages_domain` mock if missing, and runs:
  1. `web_apps_lumen`: default file; `module.web_apps` has projects `lumen`, `lumen-staging`, each `production_branch = "main"` and no `source` (`data-model.md` Web app project.production_branch, Web app project.source); domains `lumen.appliedintelligent.com`, `lumen-staging.appliedintelligent.com` (Web app project.custom domain); zone records include proxied CNAMEs at both names (Web app project.DNS record).
  2. `web_apps_two`: `products_file = "tests/fixtures/products-two.yaml"`; four projects, four domains, four CNAMEs, four accepted API names.
  3. `output_web_apps`: output `web_apps.lumen.production.hostname` and `.staging.project` as in research R10.
  Confirm they fail.

### Implementation for User Story 2

- [X] T012 [US2] In `stacks/global/products.tf`, add `module "web_apps"` (`source = "../../modules/pages"`, `account_id = var.cloudflare_account_id`, `sites = module.products.web_apps`) and a local `web_app_records`: per project, key `cname-<label>`, `name = module.web_apps.projects[k].hostname`, `type = "CNAME"`, `content = module.web_apps.projects[k].subdomain`, `ttl = 1`, `proxied = true`, comment carrying the tag marker as other generated records do (research R5).
- [X] T013 [US2] Move `generated_records` from `stacks/global/alert-mail.tf` to `stacks/global/domains.tf`, merging alert mail's records and `local.web_app_records` for `appliedintelligent.com` without `try()` (keep the existing comment on why). The existing test that no generated key collides with an adopted key still passes.
- [X] T014 [US2] In `stacks/global/outputs.tf`, add output `web_apps` (research R10): product ⇒ `{ production = { project, hostname, pages_dev }, staging = { … } }`, from `module.products.products` and `module.web_apps.projects`. T011 passes.
- [X] T015 [P] [US2] Update `stacks/global/README.md`: the products file, the web app projects, the new output; regenerate its terraform-docs section if it has one.

**Checkpoint**: global plan in CI: 6 to add, 0 to change, 0 to destroy.

---

## Phase 4: User Story 3 — A web app project cannot be deleted by accident (Priority: P1) — PR 1

**Goal**: destroying or replacing a project or its domain fails the plan without `allow-destroy`
(FR-006; research R6).

**Independent Test**: on the trial draft PR (Phase 8), removing `lumen` fails the global plan.

- [X] T016 [P] [US3] Add to `scripts/tests/changed-roots.test.sh` (or a new `scripts/tests/plan-guard.test.sh`) a grep check that `.github/workflows/plan.yml`'s global guard pattern matches `cloudflare_pages_project`, `cloudflare_pages_domain` and `cloudflare_r2_bucket`. Confirm it fails for `cloudflare_pages_domain`.
- [X] T017 [US3] In `.github/workflows/plan.yml`, change the global guard's pattern to `cloudflare_r2_bucket|cloudflare_pages_(project|domain)` and its message to "global's backup stores, Pages projects or their domains"; update the comment to cite spec 016 R6. T016 passes.

---

## Phase 5: User Story 6 (global part) — No other address changes (Priority: P1) — PR 1

**Goal**: a product name whose addresses clash with an existing name fails global's plan (FR-011;
US5 scenario 2).

- [X] T018 [US6] Create `stacks/global/tests/fixtures/products-clash.yaml` (`customer: {}`, whose `customer` label is an adopted record) and add an `expect_failures = [output.web_apps]` run in `stacks/global/tests/global.tftest.hcl`. Confirm it fails (nothing refuses it yet).
- [X] T019 [US6] In `stacks/global/outputs.tf`, add a precondition to `web_apps`: no label in `module.products.labels` (as `<label>.appliedintelligent.com`) is an adopted record name, an alert-mail record name, or a key of the zone's fixed `records_owned_elsewhere`; the message names the clashes. T018 passes.
- [X] T020 Run `scripts/run-tests.sh`, `bash scripts/tests/changed-roots.test.sh`, `terraform fmt -check -recursive`, `tflint --recursive`, `pre-commit run --all-files` where installed. Open PR 1, titled "Add Pages projects and addresses for the first product, lumen (no spend)". Body: expected global plan 6/0/0 (contracts/stacks.md); cost 0 USD; uat not required; rollback: a revert with `allow-destroy` stating why; the products file and the constitution X exception (plan.md Complexity Tracking). Confirm the counts on `plan.yml`'s comment and that only global planned. Done 2026-12-16: #101; its global plan posted 0 to import, 6 to add, 0 to change, 0 to destroy. `pre-commit` first failed on a missing final newline in `modules/products/README.md`, fixed in `dc099f8`. The two `scope-proof` shell tests hang on Windows (before this change too) and were left to CI.
- [X] T021 (owner) Merge PR 1 and apply global with the reviewed counts. Check V1 (next global plan empty) and V2 (CNAME creation) per research R5; on V2's failure adopt the record with an `import` block in a follow-up PR. Done 2026-12-16: run 49680386130, 6/0/0, approved on the owner's instruction; V2 settled (no conflict); V1 at the next global plan.

**Checkpoint**: PR 1 applied; both projects exist with their domains.

---

## Phase 6: User Story 1 — The product's API answers at its production and staging addresses (Priority: P1) — PR 2

**Goal**: `lumen-api` and `lumen-api-staging` on the `app` tunnel, public, to Caddy on port 80
(FR-002; research R4).

**Independent Test**: prod plan adds the two tunnel records and changes the `app` tunnel
configuration in place; after the apply both addresses answer from Caddy (quickstart P2, P3).

- [X] T022 [US1] Create branch `016-product-addresses-2-prod` from `main` after PR 1 merges. Done: stacked on `016-product-addresses-1-global` instead of waiting for the merge.

### Tests for User Story 1

- [X] T023 [US1] In `stacks/prod/tests/prod.tftest.hcl`, add runs:
  1. `product_api_routes`: `module.tunnel["app"]`'s ingress has `lumen-api.appliedintelligent.com` and `lumen-api-staging.appliedintelligent.com` to `http://localhost:80` (`data-model.md` API route.service), no Access application for either (API route.access), and DNS records for both (API route.DNS record); `module.tunnel["workers"]` has neither.
  2. `product_label_clash`: the default products file with `servers` overridden so `workers` has a route `"lumen-api"`; `expect_failures = [output.product_apis]` (`data-model.md` API route.Rule).
  3. `product_server_missing`: `servers` without `app`, `expect_failures = [output.product_apis]`.
  Confirm they fail.

### Implementation for User Story 1

- [X] T024 [US1] In `stacks/prod/variables.tf`, add `products_file` as in T010. Create `stacks/prod/products.tf` with `module "products"` (same call as global) and `local.product_server = "app"` with a comment (research R4).
- [X] T025 [US1] In `stacks/prod/main.tf`, merge `each.key == local.product_server ? module.products.api_routes : {}` into `module.tunnel`'s `routes`, before the `ssh-<role>` route.
- [X] T026 [US1] In `stacks/prod/outputs.tf`, add output `product_apis` (research R10): product ⇒ `{ production = <host>, staging = <host>, monitor = { url, keyword } }`, with preconditions: `local.product_server` is a key of `var.servers`; no product label equals a route or `ssh-<role>` label of any server (message names them). T023 passes.

---

## Phase 7: User Story 4 — The owner learns when a live production API is unhealthy (Priority: P1) — PR 2

**Goal**: one paused keyword monitor per production API, switched on by its own key (FR-007–FR-009;
research R7).

**Independent Test**: the prod plan adds one paused monitor and changes no existing monitor; after
switch-on, stopping the API emails the owner (quickstart P6, P14).

### Tests for User Story 4

- [X] T027 [US4] In `stacks/prod/tests/prod.tftest.hcl`, add runs:
  1. `product_api_monitor`: `module.site_monitors` has `lumen-api.appliedintelligent.com` with URL `https://lumen-api.appliedintelligent.com/health`, type `keyword`, required keyword `"status":"ok"`, paused, name starting `CRITICAL api-down lumen-api.appliedintelligent.com managed_by=terra env=prod stack=prod role=app` (`data-model.md` API monitor.URL, API monitor.type, API monitor.name, API monitor.switch); no monitor for `lumen-api-staging.appliedintelligent.com`, `lumen.appliedintelligent.com` or `lumen-staging.appliedintelligent.com` (FR-017).
  2. `product_monitor_switch`: `site_monitors_enabled = { "lumen-api.appliedintelligent.com" = true }` unpauses only that monitor; the apex, staging and auth monitors keep their values.
  3. Update the existing monitor-count assertions (three site monitors) to four.
  Confirm they fail.

### Implementation for User Story 4

- [X] T028 [US4] In `stacks/prod/main.tf`, merge into `local.site_checks` `{ for h, m in module.products.api_monitors : h => merge(m, { role = local.product_server }) }`, with a comment citing spec 016 R7 and the FR-017 exception. T027 passes.

---

## Phase 8: User Story 5 — Adding the next product is one reviewed entry (Priority: P1) — PR 2, then a draft PR

**Goal**: the monitor budget fails the plan past the free plan, and a second product needs one entry
(FR-010, FR-015; research R8).

**Independent Test**: a draft PR adding `demo: {}` posts global +6 and prod +3 / 1 in place, and
changes no other file (quickstart P9).

- [X] T029 [US5] Create `stacks/prod/tests/fixtures/products-many.yaml` with `lumen`, `a`, `b`, `c`, `d` (5 products: 3 + 5 + 3 = 11) and `products-four.yaml` with `lumen`, `a`, `b`, `c` (10). In `stacks/prod/tests/prod.tftest.hcl` add runs: `monitor_budget_full` (`products-four.yaml` plans) and `monitor_budget_exceeded` (`products-many.yaml`, `expect_failures = [output.product_apis]`); `budget_variables` expect failures for `betterstack_free_monitors = 0` and `betterstack_monitors_elsewhere = -1`. Confirm they fail.
- [X] T030 [US5] In `stacks/prod/variables.tf`, add `betterstack_free_monitors` (default 10) and `betterstack_monitors_elsewhere` (default 3) with validations and descriptions per `data-model.md` Monitor budget.betterstack_free_monitors and Monitor budget.betterstack_monitors_elsewhere. In `stacks/prod/outputs.tf`, add the budget precondition to `product_apis` (`data-model.md` Monitor budget rule): its message states the count, the limit and "Better Stack free plan". T029 passes.
- [ ] T031 (owner, after PR 2 merges) Open a draft PR from a scratch branch that only adds `demo: {}` to `stacks/products.yaml`. Confirm both plans posted: global 6/0/0, prod 3/1/0, nothing else (SC-005). Then also remove `lumen` and confirm the global plan fails the `allow-destroy` guard naming `lumen` and `lumen-staging` (SC-006). Link the PR in the proof and close it unmerged.

---

## Phase 9: User Story 7 — Tests prove the settings without touching the outside services (Priority: P2) — PR 2

**Goal**: the guarded settings fail the tests when loosened (FR-014).

- [X] T032 [US7] Run `scripts/run-tests.sh`; all pass without credentials. On a scratch copy (never committed), check each makes a test fail: (1) `api_routes` access `people`; (2) the monitor's keyword removed (status check); (3) `site_monitors_enabled` defaulting `lumen-api` to true; (4) `betterstack_free_monitors` default 20; (5) the budget precondition removed; (6) a staging API monitor added. Record the outcome in PR 2's body. Done 2026-12-16: (1) people → 2 runs fail; (2) no keyword → `product_api_monitor` fails; (3) on by default → `monitors_paused` fails; (4) limit 20 → `monitor_budget_exceeded` fails; (5) budget never failing → `monitor_budget_exceeded` fails; (6) staging monitored → 5 runs fail.

---

## Phase 10: Polish & Cross-Cutting (PR 2)

- [X] T033 [P] In `docs/runbook.md`, add `## api-down` and `## product-add` per contracts/stacks.md "Runbook entries"; in `site-down`, mention that product APIs use `api-down`.
- [X] T034 [P] Create `docs/fabrica/product-addresses.md` (F1–F5 and the address table) and `docs/pons/product-addresses.md` (P1–P4 and the address table) from contracts/handover.md, headed like `docs/fabrica/image-registry.md` and `docs/pons/auth-addresses.md`.
- [X] T035 [P] Create `docs/proofs/0016-product-addresses.md` with quickstart.md tables P1–P14, all "owner to check".
- [X] T036 [P] Update `stacks/prod/README.md` (products, the API routes, the monitor, the budget variables); regenerate its terraform-docs section if it has one.
- [X] T037 Update `CLAUDE.md` "Current state" with spec 016 in code (products file, both modules, the outputs, the budget, the X exception, owner steps, linked fabrica and pons work) and the build guide's monitor and stacks rows in `terra Infrastructure Repository Build Guide.md`.
- [X] T038 Run `scripts/run-tests.sh`, `bash scripts/tests/changed-roots.test.sh`, `terraform fmt -check -recursive`, `tflint --recursive`, `pre-commit run --all-files` where installed. Open PR 2, titled "Add lumen's API addresses on the app tunnel and a paused API monitor (no spend)". Body: expected prod plan 3/1/0, no change to the apex, staging or auth monitors; cost 0 USD (7 of 10 free monitors, room for 3 more products); uat not required; rollback: a revert; linked work: fabrica (health page, deploys), pons (Caddy dispatch). Confirm the counts on `plan.yml`'s comment. Done 2026-12-16: #102, stacked on #101 (retarget to `main` after #101 merges); its prod plan posted 0 to import, 3 to add, 1 to change, 0 to destroy (the two records, the paused keyword monitor; the `app` tunnel configuration in place).
- [X] T039 (owner) Merge PR 2 and apply prod with the reviewed counts. Done 2026-12-16: run 49737536752, 3/1/0, approved on the owner's instruction.
- [ ] T040 (owner) Run quickstart P1–P8, then T031 (P9–P11); record in `docs/proofs/0016-product-addresses.md`.

---

## Phase 11: Switch-on — PR 3 (after fabrica's API serves `/health`)

- [ ] T041 (owner) Confirm P12: `https://lumen-api.appliedintelligent.com/health` answers 2xx with `"status":"ok"`.
- [ ] T042 Add `"lumen-api.appliedintelligent.com" = true` to the `site_monitors_enabled` default in `stacks/prod/variables.tf`; update the paused assertion in `stacks/prod/tests/prod.tftest.hcl`. Open PR 3, titled "Switch on lumen's API monitor (no spend)". Expected plan 0/1/0, that monitor only.
- [ ] T043 (owner) Apply PR 3; run P13–P14 (spec 014 V1 applies: if a failing page still passes, follow up with `expected_status_code`). Record the results.

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → Phases 3–5 (PR 1)**. T021 (PR 1 apply) precedes T039 (PR 2 apply).
- **Phase 3 (US2)** needs Phase 2. **Phase 4 (US3)** is independent of Phase 3 (different files).
  **Phase 5** needs T014 (the `web_apps` output).
- **Phase 6 (US1)** needs PR 1 merged (T022). **Phase 7 (US4)** needs T024. **Phase 8** T029–T030
  need T026; T031 needs PR 2 merged. **Phase 9** needs Phases 6–8. **Phase 10** needs Phase 9.
- **Phase 11** waits on fabrica's API.

### Parallel opportunities

- T003, T006, T007 and T009 are separate files: parallel. T002 runs alongside them.
- T015 and T016–T017 can run alongside T012–T014.
- In PR 2, prod test tasks share `prod.tftest.hcl`: sequential. T033–T036 are separate files: parallel.

## Implementation Strategy

- **MVP**: PR 1 (US2, US3: the web app projects at their addresses, protected) — usable by fabrica
  for deploys before any API exists.
- **Then**: PR 2 (US1, US4, US5: the API addresses, the paused monitor, the budget).
- **Proof of scale**: the trial draft PR (T031) shows the second product is one entry.
- **Last**: the switch-on, alone, when the API serves its health page.

---

## Phase 12: Convergence

- [X] T044 CRITICAL: give each web app CNAME in `local.web_app_records` (`stacks/global/products.tf`) the tag marker as its comment, `managed_by=terra env=prod stack=global role=web-app`, as tunnel records carry theirs; assert it in `stacks/global/tests/global.tftest.hcl` (`web_apps_lumen`); the global plan updates the two live records in place, nothing else, per Constitution X (contradicts)
- [X] T045 CRITICAL: record that Cloudflare Pages projects carry no tags (so the marker lives on their records and the product's monitor name) in the header comment of `stacks/products.yaml` and in `stacks/global/README.md` "What it owns", citing spec 008's recorded gap, per Constitution X and plan gate 10 (partial)
- [X] T046 Allow an empty `sites` map in `modules/pages/variables.tf` (keep the key and hostname rules) and add a run to `modules/pages/tests/pages.tftest.hcl` planning zero projects, so retiring the last product reaches the `allow-destroy` guard instead of failing validation, per spec Edge Cases "A product is retired" and FR-006 (partial)
