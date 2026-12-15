---

description: "Task list for the login addresses: the public sign-in address and the owner-only administration address"
---

# Tasks: Login Addresses — the public sign-in address and the owner-only administration address

**Input**: Design documents from `specs/014-auth-addresses/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 6, FR-013). Each story's test tasks
come first and must fail before their implementation exists. All are `terraform test` runs, plan
only, with mocks.

**Organization**: grouped by user story. Delivery is two PRs now and one switch-on later (research R7):

- **PR 1, global**: Phase 2. Accepts `auth` and `auth-admin` as prod's. It must be applied before
  PR 2's apply.
- **PR 2, prod**: Phases 3–9. The two routes, the Access application, the paused sign-in monitor and
  the per-address switches.
- **PR 3, prod switch-on**: Phase 10. Only after pons brief 6 serves `/health/ready`.

**Agent rule**: tasks marked **(owner)** are done only by the owner: applies with the reviewed
counts, real browser and curl checks, Better Stack console checks, and recording proofs. Agents run
`plan`, tests and checks. They never apply, and never read `*.tfvars`, state, keys or secret contents
(CLAUDE.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: the user story (US1–US6) the task serves

---

## Phase 1: Setup

- [X] T001 Create branch `014-auth-addresses-1-global` from `main` for PR 1 (the spec documents go in this PR, under `specs/014-auth-addresses/`).
- [X] T002 Create branch `014-auth-addresses-2-prod` from `014-auth-addresses-1-global` for PR 2, and rebase it on `main` once PR 1 merges.

---

## Phase 2: Foundational — PR 1, global (applied before PR 2's apply)

**Purpose**: global's guard accepts tunnel CNAMEs at the two new names and still rejects anything
else (FR-005; research R2; contracts/global-and-prod.md PR 1).

- [X] T003 In `stacks/global/tests/global.tftest.hcl`, add `"auth.appliedintelligent.com" = "prod"` and `"auth-admin.appliedintelligent.com" = "prod"` to the expected `records_owned_elsewhere` map, next to `grafana.appliedintelligent.com` (around line 176). Confirm the run fails.
- [X] T004 In `stacks/global/domain_appliedintelligent_com.tf`, add the same two entries under `records_owned_elsewhere`, after `grafana.appliedintelligent.com`, with the comment `# The shared login service's addresses on the app tunnel (spec 014 R1, R2).` Extend the header comment: `auth` is reused by prod since spec 014. T003 passes.
- [X] T005 Run `scripts/run-tests.sh` and `terraform fmt -check -recursive`. Open PR 1, titled "Let prod own the auth and auth-admin names (no live change)". Body:
  - expected plan: no resource changes;
  - cost: 0 USD;
  - uat test: not required;
  - rollback: a revert.

  Confirm on `plan.yml`'s comment that global plans with 0 to add, 0 to change and 0 to destroy. Done 2026-12-15: #90. Its first global plan failed on a spec 012 defect (the alert-mail DKIM record compared in Oracle's form), fixed by #91; #90 is stacked on #91 and plans "No changes".
- [X] T006 (owner) Merge PR 1 and apply global with the reviewed counts (0/0/0). Done 2026-12-15: #90 merged as `f573eaf`; no apply, its plan on `main` showed "No changes".

**Checkpoint**: PR 1 merged and applied. PR 2's code can proceed before this; only PR 2's apply waits.

---

## Phase 3: User Story 1 — Users reach sign-in at the public address (Priority: P1) 🎯 MVP

**Goal**: `auth.appliedintelligent.com` reaches `app`'s Caddy through the `app` tunnel, with no Access
in front of it (FR-001, FR-003, FR-004).

**Independent Test**: The prod plan adds the `auth` CNAME and its ingress rule, and no Access
application for `auth`. After the apply, P2 and P3 in quickstart.md pass.

- [X] T007 [US1] In `stacks/prod/tests/prod.tftest.hcl`, add run `auth_is_public_on_app`. It asserts:
  - `module.tunnel["app"].public_hostnames` contains `auth.appliedintelligent.com`;
  - `module.tunnel["app"].cloudflare_dns_record.this["auth"]` has `name = "auth.appliedintelligent.com"`, `type = "CNAME"` and `proxied = true`;
  - the tunnel configuration's ingress has `{ hostname = "auth.appliedintelligent.com", service = "http://localhost:80" }` and still ends with `http_status:404`;
  - `module.tunnel["app"].cloudflare_zero_trust_access_application.this` has no `auth` key. Done: asserted through the tunnel module's outputs (`routes`, `public_hostnames`, `access_app_ids`), since a test cannot read a nested module's resources; `modules/tunnel/tests` already proves the ingress order and the people-only policy.

  Confirm it fails.
- [X] T008 [US1] In `stacks/prod/servers.tf`, add `"auth" = { service = "http://localhost:80", access = "public" }` to `servers.app.routes` (data-model.md `Route.service`, `Route.access`; entry `auth` in "New entries in `app`"), with the comment `# Shared login service, public: every product signs in here (spec 014 FR-001). Caddy dispatches to Keycloak (pons).` T007 passes.

**Checkpoint**: `terraform -chdir=stacks/prod validate` passes and the prod tests are green.

---

## Phase 4: User Story 2 — Only the owner reaches the administration pages (Priority: P1)

**Goal**: `auth-admin.appliedintelligent.com` reaches the same Caddy, behind an Access application with
the `prod-people` policy only (FR-002).

**Independent Test**: The prod plan adds the `auth-admin` CNAME, its ingress rule and the
`prod-app-auth-admin` Access application with exactly one policy. After the apply, P4 and P5 pass.

- [X] T009 [US2] In `stacks/prod/tests/prod.tftest.hcl`, add run `auth_admin_owner_only`. It asserts:
  - `cloudflare_zero_trust_access_application.this["auth-admin"]` exists in `module.tunnel["app"]`, with `name = "prod-app-auth-admin"` and destination `auth-admin.appliedintelligent.com`;
  - its `policies` has length 1, and that one is the people policy id from `module.access.policy_ids.people` (no `ci` policy);
  - `public_hostnames` excludes `auth-admin.appliedintelligent.com`. Done: as T007; the single people policy per `people` route is proved in `modules/tunnel/tests`.

  Confirm it fails.
- [X] T010 [US2] In `stacks/prod/servers.tf`, add `"auth-admin" = { service = "http://localhost:80", access = "people" }` to `servers.app.routes` (data-model.md entry `auth-admin`; data-model.md Access application), with the comment `# The login service's admin pages: owner only, behind Access; CI refused (spec 014 FR-002).` T009 passes.

---

## Phase 5: User Story 3 — The owner learns when sign-in stops working (Priority: P1)

**Goal**: one keyword monitor on `https://auth.appliedintelligent.com/health/ready` that expects
`"UP"`, named CRITICAL `sign-in-down`. The apex and staging monitors are unchanged (FR-006, FR-007,
FR-010; research R3, R4).

**Independent Test**: In the module and prod tests, the auth monitor's URL, type, keyword and name
are as data-model.md says, and the existing two keep `status`, `https://<host>/` and their names.

- [X] T011 [P] [US3] In `modules/uptime-monitor/tests/uptime_monitor.tftest.hcl`, change the `hostnames` variables to the new object form (data-model.md `Site monitor`; research R4): `"example.com" = { role = "app" }` and `"staging.example.com" = { role = "app" }`. Add `"auth.example.com" = { role = "app", path = "/health/ready", keyword = "\"UP\"", runbook_entry = "sign-in-down" }`. Then:
  - update `one_paused_monitor_per_site` to three keys;
  - keep its assertions for the two default sites (`url == "https://${h}/"`, `monitor_type == "status"`, name `CRITICAL site-down …`);
  - add run `keyword_monitor`, which asserts that `auth.example.com` has `url = "https://auth.example.com/health/ready"`, `monitor_type = "keyword"`, `required_keyword = "\"UP\""`, `check_frequency = 180`, `email = true` and `pronounceable_name = "CRITICAL sign-in-down auth.example.com managed_by=terra env=prod stack=prod role=app"`;
  - add run `rejects_a_path_without_slash` (`path = "health"`, `expect_failures = [var.hostnames]`).

  Confirm they fail.
- [X] T012 [US3] In `modules/uptime-monitor/variables.tf`, change `hostnames` to `map(object({ role = string, path = optional(string, "/"), keyword = optional(string), runbook_entry = optional(string, "site-down") }))` (data-model.md `Route.monitor.path`, `Route.monitor.keyword`, `Route.monitor.runbook_entry`). Keep the hostname validation on the keys. Add validations:
  - every `path` starts with `/`;
  - every `runbook_entry` matches `^[a-z][a-z0-9-]+$`.

  Remove the module-wide `runbook_entry` variable.
- [X] T013 [US3] In `modules/uptime-monitor/main.tf`, set the following from each entry (data-model.md `Site monitor.url`, `.monitor_type`, `.required_keyword`, `.pronounceable_name`):
  - `url = "https://${each.key}${each.value.path}"`;
  - `monitor_type = each.value.keyword == null ? "status" : "keyword"`;
  - `required_keyword = each.value.keyword`;
  - the name using `each.value.runbook_entry` and `each.value.role`.

  Update the header comment (spec 014 R3, R4). T011 passes. Regenerate `modules/uptime-monitor/README.md` with `terraform-docs markdown table --output-file README.md modules/uptime-monitor`.
- [X] T014 [US3] In `stacks/prod/tests/prod.tftest.hcl`, add run `sign_in_monitor`. It asserts:
  - `module.site_monitors.monitor_ids` has exactly the keys `appliedintelligent.com`, `staging.appliedintelligent.com` and `auth.appliedintelligent.com`;
  - the auth monitor has `url` ending `/health/ready`, `monitor_type = "keyword"`, `required_keyword = "\"UP\""` and a name starting `CRITICAL sign-in-down auth.appliedintelligent.com`;
  - the apex and staging monitors keep `monitor_type = "status"` and `url = "https://<host>/"`. Done: assertions read the module's new output `checks` (research R5, changed at implementation).

  Add run `monitor_only_on_public_routes`: a `servers` value whose `grafana` route carries a `monitor` gets `expect_failures = [var.servers]`. Confirm both fail.
- [X] T015 [US3] In `stacks/prod/servers.tf`:
  - extend the route object type with `monitor = optional(object({ path = optional(string, "/"), keyword = optional(string), runbook_entry = optional(string, "site-down") }))` (data-model.md `Route.monitor`);
  - add a validation that `monitor` is null unless `access == "public"`, with an error naming the server and label (data-model.md `Route.monitor`: only on public routes; FR-007);
  - add `monitor = { path = "/health/ready", keyword = "\"UP\"", runbook_entry = "sign-in-down" }` to the `auth` route (data-model.md entry `auth`; research R3);
  - update the `routes` comment.
- [X] T016 [US3] In `stacks/prod/main.tf`, build the `site_monitors` `hostnames` from `var.servers` instead of `module.tunnel[*].public_hostnames`: for each role and each route with `access == "public"`, use `(label == "@" ? local.zone_name : "${label}.${local.zone_name}") => merge({ role = role }, r.monitor == null ? {} : r.monitor)`. Keep the existing comment's meaning and cite spec 014 R4. Confirm `modules/tunnel` is unchanged: its object type drops `monitor`. T014 passes, and the existing `monitors_paused` run still passes, extended to include the auth key as `true`.

---

## Phase 6: User Story 4 — Each address's monitor is switched on by itself (Priority: P1)

**Goal**: `site_monitors_enabled` (`map(bool)`, default `{}`) replaces `sites_monitored`. A misspelt
key fails the plan; switching one address changes one monitor (FR-008, FR-009; research R5, R6).

**Independent Test**: The module and prod tests below pass, and the PR 2 plan shows no change to the
apex or staging monitors.

- [X] T017 [P] [US4] In `modules/uptime-monitor/tests/uptime_monitor.tftest.hcl`:
  - set the file's default `enabled = {}`;
  - replace `enabled_unpauses` with `one_switch_unpauses_one`: `enabled = { "auth.example.com" = true }` leaves only that monitor `paused = false` and the other two `true`;
  - add `rejects_an_unknown_switch`: `enabled = { "nope.example.com" = true }`, `expect_failures = [var.enabled]`.

  Confirm they fail.
- [X] T018 [US4] In `modules/uptime-monitor/variables.tf`, change `enabled` to `map(bool)`, default `{}` (data-model.md `Monitor switches`). Add a validation `alltrue([for h in keys(var.enabled) : contains(keys(var.hostnames), h)])` whose error message lists the unknown keys. In `main.tf`, set `paused = !lookup(var.enabled, each.key, false)` (data-model.md `Site monitor.paused`). T017 passes. Regenerate the module README.
- [X] T019 [US4] In `stacks/prod/tests/prod.tftest.hcl`:
  - replace run `monitors_enabled` with `one_site_switched_on`: `site_monitors_enabled = { "auth.appliedintelligent.com" = true }` unpauses only the auth monitor;
  - add `unknown_site_switch_fails`: a misspelt hostname gets `expect_failures = [module.site_monitors.var.enabled]`, or the form `terraform test` accepts for a module variable; record which form in research.md R5 if it differs. Done: `expect_failures` cannot name a module variable, so prod validates the keys itself and the run expects `var.site_monitors_enabled` (research R5).

  Confirm they fail.
- [X] T020 [US4] In `stacks/prod/variables.tf`, replace `sites_monitored` with `site_monitors_enabled`: `map(bool)`, default `{}` (data-model.md `Monitor switches`), with the description `Full hostname => true to switch that public address's outside monitor on. Missing = off (paused). Each address is switched on by itself once it serves (spec 014 FR-008); a key that is not a monitored address fails the plan.` In `stacks/prod/main.tf`, pass `enabled = var.site_monitors_enabled`. T019 passes.
- [X] T021 [US4] Search for `sites_monitored` with `grep -rn sites_monitored --exclude-dir=.terraform --exclude-dir=specs`, and update every live reference:
  - `stacks/prod/README.md`;
  - `docs/runbook.md` `site-down`;
  - `terra Infrastructure Repository Build Guide.md` (lines ~54 and ~339);
  - `.github/workflows/*` if any.

  Proof 0004 is history and stays.

---

## Phase 7: User Story 5 — No other name in the domain changes (Priority: P1)

**Goal**: prod adds exactly the two names; global changes nothing (FR-005, SC-003).

**Independent Test**: The prod test of owned hostnames and the PR 2 plan review.

- [X] T022 [US5] In `stacks/prod/tests/prod.tftest.hcl`, update the run whose message is "Prod owns exactly the five hostnames global accepts" to the seven hostnames, adding `auth.appliedintelligent.com` and `auth-admin.appliedintelligent.com` (data-model.md Route, "prod owns 7 hostnames"). Update its message to "seven" and cite spec 014 FR-005. The run passes.
- [X] T023 [US5] Run `terraform -chdir=stacks/prod plan` (CI's `plan.yml` on PR 2, or locally only if the owner provides the backend). Confirm the counts in contracts/global-and-prod.md "Expected prod plan":
  - 4 to add;
  - 1 to change: only `module.tunnel["app"].cloudflare_zero_trust_tunnel_cloudflared_config.this`;
  - 0 to destroy;
  - no change to `module.site_monitors.betteruptime_monitor.this["appliedintelligent.com"]` or `["staging.appliedintelligent.com"]`.

  If those two show `paused` changing, stop and apply research R6 (match their keys in `site_monitors_enabled`). Do not accept the change.

---

## Phase 8: User Story 6 — Tests prove the settings (Priority: P2)

**Goal**: The guards fail when loosened (FR-013).

**Independent Test**: `scripts/run-tests.sh` passes with no cloud credentials, and each mutation below
makes it fail. Done 2026-12-15 on #89 (run 49591115696): 4 to add (`auth`, `auth-admin` records, `prod-app-auth-admin`, the `auth` monitor: keyword, paused, `/health/ready`, `CRITICAL sign-in-down …`), 1 in place (the `app` tunnel configuration: ingress re-sorted with the two new hostnames, still ending in `http_status:404`), 0 to destroy; the apex and staging monitors unchanged. The plan comment shows `required_keyword` as "(redacted)": `plan-comment.sh` redacts any attribute whose name contains "key".
- [X] T024 [US6] Run `scripts/run-tests.sh` and confirm every suite passes without cloud credentials.
- [X] T025 [US6] Mutation check, reverting each change after its run:
  1. `auth-admin` access set to `public`, then to `people-and-ci`: T009 fails.
  2. The `auth` route's `monitor` removed: T014 fails.
  3. The `site_monitors_enabled` default set to `{ "auth.appliedintelligent.com" = true }`: `monitors_paused` fails.
  4. `paused = false` hard-coded in the module: the module tests fail. Done 2026-12-15: (1) public → 4 runs fail, people-and-ci → `auth_admin_owner_only` fails; (2) `sign_in_monitor` fails; (3) caught by the switch validation in `raised_limits_allow` (a servers list without `auth`), which stops the file before `monitors_paused`; (4) 3 module runs fail.

  Record the outcome in the PR body.

---

## Phase 9: Polish & Cross-Cutting (PR 2)

- [X] T026 [P] In `docs/runbook.md`, add the entry `## sign-in-down` (contracts/global-and-prod.md, "Runbook entries"): alert, means, first checks, and switch-on (check `"UP"` by hand first). Rewrite `site-down` for the per-address switch `site_monitors_enabled`.
- [X] T027 [P] Create `docs/pons/auth-addresses.md` from contracts/pons-handover.md (C1–C8), with a header in the style of `docs/pons/backup-heartbeats.md`.
- [X] T028 [P] Create `docs/proofs/0014-auth-addresses.md` with the quickstart.md tables P1–P12, all marked "owner to check".
- [X] T029 [P] Update `stacks/prod/README.md` (routes, the monitor, the switch) and regenerate its terraform-docs section if it has one.
- [X] T030 Update `CLAUDE.md` "Current state" with spec 014 in code: the routes, the owner-only `auth-admin`, the sign-in monitor and `site_monitors_enabled`, the owner steps and the linked pons brief 6. Also update the build guide's monitor rows.
- [X] T031 Run `scripts/run-tests.sh`, `terraform fmt -check -recursive`, `tflint --recursive` and `pre-commit run --all-files` where installed (CI runs the rest). Open PR 2, titled "Add the auth and auth-admin addresses on the app tunnel and a paused sign-in monitor (no spend)". Body:
  - expected counts 4/1/0, confirmed on `plan.yml`'s comment;
  - no change to existing monitors;
  - cost: 0 USD (3 of 10 free monitors);
  - uat test: not required (no server-level change);
  - rollback: a revert;
  - linked work: pons brief 6;
  - delete `TF_VAR_sites_monitored` if it is set (research R6). Done 2026-12-15: #89, stacked on #90.
- [X] T032 (owner) Merge PR 2 and apply prod with the reviewed counts. Confirm V2 (keyword type accepted on the free plan); if the apply refuses it, fall back to `expected_status_code` [200] per research V2. Done 2026-12-15: #89 merged as `a7521f3`; run 49595410006, 4/1/0; V2 settled (keyword accepted).
- [ ] T033 (owner) Run proofs P1–P8 in quickstart.md and record them in `docs/proofs/0014-auth-addresses.md`.

---

## Phase 10: Switch-on — PR 3 (after pons brief 6 serves `/health/ready`)

- [ ] T034 (owner) Confirm P9: `https://auth.appliedintelligent.com/health/ready` shows `"UP"`.
- [ ] T035 Set the `site_monitors_enabled` default in `stacks/prod/variables.tf` to `{ "auth.appliedintelligent.com" = true }`, and update `monitors_paused` in `stacks/prod/tests/prod.tftest.hcl`. Open PR 3, titled "Switch on the sign-in monitor (no spend)". Expected plan: 0/1/0, that monitor only (SC-006).
- [ ] T036 (owner) Apply PR 3. Run P10–P12, including V1 (stop Keycloak or its database connection; email within 10 minutes; resolves). Record the results. If V1 fails, open a follow-up to `expected_status_code` [200].

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2 (PR 1)**. PR 1's apply (T006) must precede PR 2's apply (T032).
- **Phases 3 and 4** (US1, US2) are independent of each other; both edit `servers.tf` and
  `prod.tftest.hcl`, so do them in sequence.
- **Phase 5** (US3) needs the `auth` route from Phase 3. T011–T013 (module) can run alongside
  Phases 3–4.
- **Phase 6** (US4) needs T013, because the module's `main.tf` is shared.
- **Phase 7** needs Phases 3–6. **Phase 8** needs Phases 3–7. **Phase 9** needs Phase 8.
- **Phase 10** waits on pons brief 6.

### Parallel opportunities

- T011 and T017 are both in the module test file: sequential. The module work (T011–T013, T017–T018)
  can run in parallel with the prod route work (T007–T010).
- T026, T027, T028 and T029 are separate files: parallel.

## Implementation Strategy

- **MVP**: PR 1 plus US1 (the public address).
- **Shipped together**: US2 is shipped in the same PR, because the admin pages must never exist
  without their gate.
- **Monitors**: US3 and US4 complete the monitoring. US5 and US6 are verification.
- **Delivery**: one PR per stack, each applied before the next. The switch-on comes last and stands
  alone.
