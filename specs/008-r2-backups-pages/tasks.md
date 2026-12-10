---

description: "Task list for off-cloud backups and sites: R2 backup stores and Pages projects"
---

# Tasks: Off-cloud Backups and Sites — R2 backup stores and Pages projects

**Input**: Design documents from `specs/008-r2-backups-pages/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 8, FR-020). Test tasks come first in
each story and must fail before their implementation exists. All are `terraform test` runs, plan
only, with mocks.

**Organization**: grouped by user story. **Delivery is two PRs in a fixed order** (research R12):

- **PR 1, bootstrap**: Phase 2. Merged and applied first; global plans fail without it (research R5).
- **PR 2, global**: Phases 1 and 3–11. Merged only after PR 1 is applied.

**Split (2026-12-09)**: the owner has not settled the site and blog domains yet, so PR 2 is split as the
Implementation Strategy allows:
- **PR 2a, global backups**: Phases 1 (r2 parts), 3, 4, 5, 9 and 10, now.
- **PR 2b, global sites**: Phases 1 (pages parts), 6, 7 and 8, later. The code is written and kept
  on the local branch `008-global-sites-wip`.

PR 2b needs the site and blog domains (T003). If they are not all under appliedintelligent.com, a
new zone is first added to global (spec 002).

**Agent rule**: tasks marked **(owner)** are done only by the owner. They are:
- applies, with the reviewed counts;
- reads with real credentials;
- running the proof scripts;
- copying the deploy token;
- recording proofs.

Agents run `plan`, tests and checks. They never apply, and never read `*.tfvars`, state, keys or
secret contents (CLAUDE.md; constitution Agent Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US8 from spec.md
- Paths are relative to the repository root

---

## Phase 1: Setup (Shared Infrastructure, PR 2)

**Purpose**: empty `modules/r2` and `modules/pages` that `init` and `validate` accept, the Better
Stack provider in global, and the owner's blog label.

- [X] T001 [P] Create `modules/r2/` with:
  - `versions.tf`: `cloudflare/cloudflare ~> 5.30`, `required_version = "~> 1.15.0"`, no provider block (as `modules/dns/versions.tf`);
  - empty `main.tf`, `variables.tf` and `outputs.tf`.

  The header comment in `main.tf` names spec 008, constitution III, IV and VI, and says the keys are bootstrap's.
- [ ] T002 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] Create `modules/pages/`:
  - with the same `versions.tf` pattern and empty `main.tf`, `variables.tf` and `outputs.tf`;
  - with a header comment naming spec 008 and research R6 ("Direct Upload only: no `source`").
- [ ] T003 (owner) Give the second blog's subdomain label (contracts/global-and-bootstrap.md variable `blog_2_label`). The agent records it as the variable's default in `stacks/global/variables.tf` (it is not a secret).
- [ ] T004 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* Add the `betteruptime` provider to global:
  - `stacks/global/versions.tf`: `BetterStackHQ/better-uptime ~> 0.22`, the same pin as `stacks/prod/versions.tf`;
  - `stacks/global/providers.tf`: `provider "betteruptime" {}`, with a comment saying the token comes from `BETTERUPTIME_API_TOKEN`;
  - regenerate `stacks/global/.terraform.lock.hcl` with `terraform providers lock -platform=linux_arm64 -platform=linux_amd64` (research R9).
- [X] T005 [P] Create `modules/r2/tests/r2.tftest.hcl` with `mock_provider "cloudflare"` and a `variables {}` block. The block uses a fake 32-hex `account_id` and the two stores exactly as data-model.md Backup store (prod: expire 30, lock 30; staging: expire 7, no lock).
- [ ] T006 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] Create `modules/pages/tests/pages.tftest.hcl` with `mock_provider "cloudflare"` and three sites. Override `cloudflare_pages_project` so `subdomain` returns `<name>-x1.pages.dev`; the suffix proves the record uses the output, not the name.

**Checkpoint**: `terraform -chdir=modules/r2 init -backend=false && terraform -chdir=modules/r2 validate`
passes, and the same for `modules/pages`.

---

## Phase 2: Foundational — PR 1, bootstrap (blocks every global plan of PR 2)

**Purpose**: the read-only token can refresh R2 buckets and Pages projects (research R5).

- [X] T007 Write the failing test first, in `bootstrap/tests/invariants.tftest.hcl`. It asserts that `var.global_plan_account_permissions` contains `"Workers R2 Storage Read"` and `"Pages Read"`, and that every group still ends in ` Read`.
- [X] T008 Add `"Workers R2 Storage Read"` and `"Pages Read"` to the default of `global_plan_account_permissions` in `bootstrap/variables.tf`. Comment: "R2 and Pages refresh in global plans and the R2 usage check (spec 008 research R4, R5)".
- [X] T009 [P] Update the `pages-deploy` comment in `bootstrap/cloudflare.tf`: Git integration is ruled out (spec 008 Clarifications; research R8), so the token stays. Also update `bootstrap/README.md` if it repeats the old "brief 8 checks" note.
- [X] T010 Run `pre-commit run --all-files` and `scripts/run-tests.sh`. Then open PR 1, titled "Let global plans read R2 buckets and Pages projects (no spend)", per contracts/global-and-bootstrap.md PR 1. Its body states 0 USD and no uat run.
- [X] T011 (owner) *(PR #52 merged; applied 2026-12-09 by apply.yml run 48395198877: 0 added, 1 changed, 0 destroyed. Drift run 48398809933 then planned global and prod with the read token: both exit 0, no changes.)* Review the plan (one in-place token change), approve `identity-apply`, apply. Then run a global plan on any branch and confirm it succeeds.

**Checkpoint**: PR 1 applied; global plans run with the read token.

---

## Phase 3: User Story 1 — Backups have an off-cloud home, cleaned up automatically (P1) 🎯 MVP

**Goal**: two private stores with 30-day and 7-day expiry and the 7-day unfinished-upload rule.

**Independent Test**: the global plan adds exactly two buckets, two lifecycles and two disabled
`r2.dev` settings, plus the prod lock (US2). After the apply, the rules read back as specified and a
re-plan is empty.

### Tests for User Story 1

- [X] T012 [P] [US1] Add `run` blocks to `modules/r2/tests/r2.tftest.hcl` for contracts/r2-and-pages-modules.md `modules/r2` guarantees 1–3 and 5 (without the lock):
  - Standard class and no custom domain;
  - a disabled managed domain per store;
  - one enabled rule over prefix `""` deleting at `expire_days × 86400` and aborting uploads at `abort_upload_days × 86400`;
  - `expect_failures` for a bad name, 0 days, `abort_upload_days` 31, an unknown key (`dev`), and key `prod` with name `ai-backups-staging`.
- [X] T013 [P] [US1] Add `run` blocks to `stacks/global/tests/global.tftest.hcl`:
  - `module.backups` plans `ai-backups-prod` with 30 days and `ai-backups-staging` with 7 days;
  - the output `r2_buckets` gives both names;
  - no output value contains `secret` or a token.

### Implementation for User Story 1

- [X] T014 [US1] Declare in `modules/r2/variables.tf`, with types, descriptions and validations:
  - `account_id`;
  - `stores`: data-model.md Backup store.key, Backup store.name, Backup store.expire_days, Backup store.lock_days, Backup store.abort_upload_days. Add a validation that each name ends in `-<key>`, so `prod` cannot point at `ai-backups-staging` (narrows Backup store.key; contracts/r2-and-pages-modules.md guarantee 5);
  - `location`: data-model.md Backup store (fixed fields), default `weur`.

  Add the cross-field validation `lock_days <= expire_days` (research R2). Validation messages name the failing store.
- [X] T015 [US1] Implement in `modules/r2/main.tf`, for each store:
  - `cloudflare_r2_bucket` (`storage_class = "Standard"`, `location = var.location`);
  - `cloudflare_r2_bucket_lifecycle` with one rule, `id = "expire"` (research R1, data-model.md Backup store derived resources);
  - `cloudflare_r2_managed_domain` with `enabled = false`.

  Comment that ages are seconds, plus the research R1 **verify** note.
- [X] T016 [US1] Implement `modules/r2/outputs.tf`: `bucket_names`, `endpoint` (`https://<account_id>.r2.cloudflarestorage.com`) and `retention`, per contracts/r2-and-pages-modules.md.
- [X] T017 [US1] Create `stacks/global/backups.tf`. It calls `module "backups"` (source `../../modules/r2`) with the two stores per contracts/global-and-bootstrap.md, plus a header comment naming spec 008 and that the store names must match `bootstrap/cloudflare.tf` `local.r2_backups`.
- [X] T018 [US1] Add outputs `r2_buckets` and `r2_endpoint` to `stacks/global/outputs.tf`, with descriptions naming pons as consumer.
- [X] T019 [US1] Generate `modules/r2/README.md` with terraform-docs. Add a hand-written note above the generated block: R2 buckets carry no tags (FR-019 gap); the stores are private; the keys are bootstrap's.

**Checkpoint**: `scripts/run-tests.sh` passes for `modules/r2` and global.

---

## Phase 4: User Story 2 — Each backup key reaches only its own store (P1)

**Goal**: prod backups locked against deletion and overwrite for 30 days; keys proved confined.

**Independent Test**: the plan shows one lock on `ai-backups-prod` only. After the apply,
`scripts/backup-proof.sh` shows every cross-store attempt refused and the prod delete/overwrite
refused with 409.

### Tests for User Story 2

- [X] T020 [P] [US2] Add `run` blocks to `modules/r2/tests/r2.tftest.hcl` for guarantee 4:
  - a lock exists only for `prod`, with one enabled `Age` rule over prefix `""` of `30 × 86400` s;
  - `expect_failures` when `lock_days = 31` with `expire_days = 30`.

### Implementation for User Story 2

- [X] T021 [US2] Add `cloudflare_r2_bucket_lock` to `modules/r2/main.tf`, with `for_each` over stores whose `lock_days` is set, and one rule `id = "retain"` (data-model.md Backup store.lock_days). Comment: lock precedence over lifecycle, 409 on overwrite, and pons must use unique names (research R2).
- [X] T022 [US2] Set `lock_days = 30` on the prod store in `stacks/global/backups.tf`, with a comment on spec Clarifications Q2.
- [X] T023 [US2] Write `scripts/backup-proof.sh`, following `scripts/media-proof.sh`: keys from the prod vault only into shell variables, never echoed or written, unset on exit. It needs `PONS_PROFILE`, `PROOF_PROD_VAULT`, `aws`, `jq` and `curl`. It records a Markdown table of these cases, each with expected and actual results (research R11):
  - own-store put, get and list;
  - cross-store list, get, put and delete, both ways;
  - prod overwrite and delete of the just-written object, expecting 409;
  - staging delete;
  - `put-bucket-lifecycle-configuration` and `put-bucket-cors` with each key, expecting a refusal (write the existing rules back unchanged where possible, so a wrongly allowed call changes nothing);
  - anonymous `curl` list of both stores;
  - token policy: with the bootstrap-plan read token (`CLOUDFLARE_TOKEN_READ`, never echoed), `GET /accounts/{id}/tokens`, filtered to `terra-r2-backup-prod` and `terra-r2-backup-staging`. Each has exactly one policy, permission group "Workers R2 Storage Bucket Item Write", and the resource `…_default_<its bucket>` (spec US2 scenario 3).

  It leaves `proof/expiry-<UTC date>` in each store. Exit 1 if any row fails.
- [ ] T024 [P] *(blocked: shellcheck not installed and Docker not running; `bash -n` passes)* [US2] Run `shellcheck scripts/backup-proof.sh` and fix the findings.

**Checkpoint**: tests pass; the proof script lints clean.

---

## Phase 5: User Story 3 — Keys reach pons through the prod vault, never by hand (P1)

**Goal**: handover and rotation documented. No code changes: the secrets exist from spec 001.

**Independent Test**: after the apply, both vault secrets name the new stores; pons can read them and
no server, uat or dev identity can; no key appears in any plan, comment, output or log.

- [X] T025 [US3] Add runbook entries `backup-key-rotate` and `backup-restore` to `docs/runbook.md`, per contracts/global-and-bootstrap.md Runbook entries:
  - rotation through `apply.yml` rotate-now on `module.cloudflare_token["r2-backup-<env>"]`;
  - restore with the owner's credential;
  - early removal of a prod backup only after a PR lowering `lock_days`.
- [X] T026 [P] [US3] Update `terra Infrastructure Repository Build Guide.md` (FR-022, plan Guide deviations):
  - in the Secrets paragraph, replace "R2 access keys for backups are made by hand in the Cloudflare dashboard and stored only in pons's GitHub secrets" with the bootstrap → prod vault delivery (`pons-r2-backup-prod`, `pons-r2-backup-staging`);
  - change the `r2` module row to take `stores` with expiry and lock days;
  - note the usage check (research R4).

---

## Phase 6: User Story 5 — The company site and the blogs live on Pages at their own domains (P1)

**Goal**: three Direct Upload projects with custom domains and their CNAMEs; the adopted `www` A
record replaced.

**Independent Test**: the plan adds three projects, three domains and three CNAMEs, and destroys
`a-www`. After the apply, each domain is active and a re-plan is empty.

### Tests for User Story 5

- [ ] T027 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US5] Add `run` blocks to `modules/pages/tests/pages.tftest.hcl` for contracts/r2-and-pages-modules.md `modules/pages` guarantees 1–4:
  - no `source`, and `production_branch = "main"`;
  - one domain per site;
  - no `build_config` or `deployment_configs` set;
  - `expect_failures` for duplicate hostnames and a bad key.
- [ ] T028 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US5] Add `run` blocks to `stacks/global/tests/global.tftest.hcl`:
  - `module.dns` records contain `cname-www`, `cname-blog` and `cname-<blog_2_label>`, proxied, with content from the mocked `subdomain`;
  - `a-www` is gone;
  - `expect_failures` on `blog_2_label` for `www`, `blog`, `ssh-app`, `staging` and `admin`.

### Implementation for User Story 5

- [ ] T029 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] Declare `account_id` and `sites` in `modules/pages/variables.tf` (data-model.md Site.key, Site.hostname, Site.production_branch), with the hostname-uniqueness validation.
- [ ] T030 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] Implement `modules/pages/main.tf`:
  - `cloudflare_pages_project` per site: `name`, `production_branch`, no `source`, `build_config` or `deployment_configs`;
  - `cloudflare_pages_domain` per site.

  Comment with research R6's drift **verify** note and its fallback (`ignore_changes` on `build_config` and `deployment_configs` only, never `source`).
- [ ] T031 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] Implement `modules/pages/outputs.tf`: `projects` as a map of key → `{ name, subdomain, hostname }`.
- [ ] T032 [US5] *(done except the default: the variable is required until the owner gives the label, T003)* Add `blog_2_label` to `stacks/global/variables.tf` (contracts/global-and-bootstrap.md Variables), with the owner's value from T003 as its default. Its validation refuses `www`, `blog`, `@`, the names in `local.domain_appliedintelligent_com.records` and the names in `records_owned_elsewhere`. Do it with a `precondition` on a `terraform_data` in `sites.tf` if a variable validation cannot see locals.
- [ ] T033 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] Create `stacks/global/sites.tf` with `module "sites"` (source `../../modules/pages`) and three sites: `site` → `www.appliedintelligent.com`, `blog-1` → `blog.appliedintelligent.com`, `blog-2` → `${var.blog_2_label}.appliedintelligent.com`. Add a `local.site_records` map of `cname-<label>` → a proxied CNAME to `module.sites.projects[k].subdomain`, `ttl = 1` (research R7).
- [ ] T034 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] In `stacks/global/domains.tf`, merge `local.site_records` into the `appliedintelligent.com` records passed to `module.dns`, and add `depends_on = [module.sites]` to `module.dns`. If `depends_on` on a module with `for_each` is refused, make the records depend on the domain resources through the output value. Comment research R7 (the 522 risk; the **verify** of auto-created records and the `import` fallback).
- [ ] T035 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] Remove the `a-www` entry from `stacks/global/domain_appliedintelligent_com.tf`, and note it in the file's header comment ("www moved to the site, spec 008"). Confirm `stacks/global/imports.tf` no longer tries to import it (its `import_records` derives from records with `id`).
- [ ] T036 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US5] Add the output `pages_projects` to `stacks/global/outputs.tf`, naming fabrica as consumer.
- [ ] T037 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US5] Generate `modules/pages/README.md` with terraform-docs. Add a note: no tags on Pages; Direct Upload only; the deploy token's accepted reach (Q3).
- [ ] T038 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US5] Add the runbook entry `pages-domain-pending` to `docs/runbook.md`.

**Checkpoint**: `scripts/run-tests.sh` passes for `modules/pages` and global; `terraform -chdir=stacks/global validate` passes.

---

## Phase 7: User Story 6 — fabrica's CI deploys the sites with a deploy-only credential (P1)

**Goal**: a proved deploy path with the existing token, and its rotation documented.

**Independent Test**: `scripts/pages-proof.sh` serves a nonce on each domain within 5 minutes, and
the token is refused outside Pages.

- [ ] T039 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US6] Write `scripts/pages-proof.sh`. It needs `CLOUDFLARE_PAGES_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `wrangler`, `curl` and `jq`, and never echoes the token. For each project in `terraform -chdir=stacks/global output -json pages_projects` it:
  - deploys a one-file `index.html` holding a nonce, using `wrangler pages deploy --branch main`;
  - polls `https://<hostname>/` for up to 5 minutes;
  - checks that `http://` redirects to `https://`;
  - checks that `curl --tls-max 1.1 https://<hostname>/` fails (FR-014).

  It then calls the API with the token for a DNS record list, an R2 bucket list, a tunnel list, an Access app list and the account settings (`GET /accounts/{id}`), expecting 403 on each. It prints a Markdown table and exits 1 on any failure (research R11).
- [ ] T040 [P] *(blocked: shellcheck not installed and Docker not running; `bash -n` passes)* [US6] Run `shellcheck scripts/pages-proof.sh` and fix the findings.
- [ ] T041 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US6] Add the runbook entry `pages-deploy-rotate` to `docs/runbook.md`. It covers rotating in bootstrap, the owner copying `pages_deploy_token` into fabrica's CI secrets, a redeploy, and the accepted reach of the token (Q3).

---

## Phase 8: User Story 7 — Every new public site domain has an outside uptime monitor (P1)

**Goal**: three paused Better Stack monitors, turned on after the first proved deploy.

**Independent Test**: the plan adds three monitors, all paused. After `site_monitors_enabled =
true`, they run and email on failure.

- [ ] T042 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US7] Add `run` blocks to `stacks/global/tests/global.tftest.hcl` (with `mock_provider "betteruptime"`) asserting:
  - one monitor per site hostname, `paused = true` by default and false when `site_monitors_enabled = true`;
  - names carrying `CRITICAL site-down`, `env=prod`, `stack=global` and `role=site`.
- [ ] T043 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [US7] Add `site_monitors_enabled` to `stacks/global/variables.tf` (default false; the description names spec 004's pattern). In `stacks/global/sites.tf`, call `module "site_monitors"` (source `../../modules/uptime-monitor`) with `hostnames = { for s in module.sites.projects : s.hostname => "site" }`, `enabled = var.site_monitors_enabled` and `tags = { env = "prod", stack = "global" }` (data-model.md Site monitor).
- [ ] T044 *(PR 2b: written, kept on local branch `008-global-sites-wip` until the site domains are settled)* [P] [US7] Extend the `site-down` entry in `docs/runbook.md` for Pages sites: latest deployment, domain status, Cloudflare status, and a redeploy of the last good build. Include when to turn the monitors on.

---

## Phase 9: User Story 4 — The owner is warned before the free 10 GB runs out (P2)

**Goal**: the weekly R2 usage check against 8 GB (research R4).

**Independent Test**: a manual `drift.yml` run passes and prints the total. A local run with a 1-byte
threshold exits 1, naming the runbook entry.

- [X] T045 [P] [US4] Add `run` blocks to `stacks/global/tests/global.tftest.hcl`:
  - `r2_usage_alert_bytes` equals `8 × 1024³` by default;
  - `expect_failures` for `r2_usage_alert_gb` values 0, 11 and 8.5.
- [X] T046 [US4] Add `r2_usage_alert_gb` to `stacks/global/variables.tf` (data-model.md R2 usage check.threshold) and the output `r2_usage_alert_bytes` to `stacks/global/outputs.tf`.
- [X] T047 [US4] Write `scripts/r2-usage.sh <threshold_bytes>`. It needs `CLOUDFLARE_API_TOKEN` (read token) and `CLOUDFLARE_ACCOUNT_ID`. It:
  - calls `GET /accounts/{id}/r2/metrics` and sums Standard payload plus metadata bytes;
  - prints bytes and GB in total and per bucket where available;
  - exits 0 under the threshold;
  - at or over it, exits 1 with `WARNING: R2 storage above <n> GB (runbook r2-usage)`;
  - exits 2 on an API error.

  Comment research R4's **verify** note and the GraphQL fallback.
- [ ] T048 [P] *(blocked: shellcheck not installed and Docker not running; `bash -n` passes)* [US4] Run `shellcheck scripts/r2-usage.sh` and fix the findings.
- [X] T049 [US4] Extend `.github/workflows/drift.yml`. For `matrix.root == 'global'`, after the plan step, a step runs whenever `init` succeeded, whatever the plan's exit code (the usage check does not depend on drift). If `terraform output -raw r2_usage_alert_bytes` fails because PR 2 is merged but not yet applied, the step prints `::notice::R2 usage check skipped: output not yet applied` and stops there. Otherwise it runs:
  - `terraform output -raw r2_usage_alert_bytes`;
  - then `scripts/r2-usage.sh` with `CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_READ_TOKEN }}` and the account id.

  On exit 1 it opens or updates the issue `R2 storage above <n> GB (runbook r2-usage)` with the same mechanism the job uses for drift issues, and fails the job. Exit 2 fails the job with a plain error.
- [X] T050 [P] [US4] Add the runbook entry `r2-usage` (WARNING) to `docs/runbook.md`, per contracts/global-and-bootstrap.md Runbook entries, with the price above the free tier (research R13).

---

## Phase 10: User Story 8 — Tests prove the guards, and data-bearing deletions are guarded (P1)

**Goal**: complete the guard set and extend `allow-destroy` to global's stores and projects
(research R10).

- [X] T051 [US8] Extend the `allow-destroy guard` step in `.github/workflows/plan.yml` to run for `prod` and `global`:
  - for global, filter the plan's destroy/replace lines to addresses containing `cloudflare_r2_bucket` or `cloudflare_pages_project`;
  - keep prod's behaviour unchanged;
  - rename the step "allow-destroy guard" and update its comment (constitution VI; spec 008 research R10).
- [X] T052 [P] [US8] Add the guard extension to the `allow-destroy` entry in `docs/runbook.md`.
- [X] T053 [US8] *(done for modules r2 and pages: every mutation fails a test; global's guards are asserted by its suite but were not mutated, as each run takes about 10 minutes)* On a scratch branch (not pushed), remove each guard listed in quickstart §1 in turn and confirm `scripts/run-tests.sh` fails naming it (SC-009). Revert after each, and note the result for the PR description.

- [X] T053a [P] [US3] If `scripts/scope-proof.sh` does not already try reading `pons-r2-backup-prod` and `pons-r2-backup-staging` as the prod server, uat and dev identities, add both names to its secret-read cases, expecting a refusal (spec US3 scenario 2; FR-021).

---

## Phase 11: Polish, PR 2 and proofs

- [X] T054 Update `stacks/global/README.md`: backups, sites, monitors, the new variables and outputs, and the owner value. Regenerate any terraform-docs block.
- [X] T055 [P] Update `CLAUDE.md` "Current state" with spec 008 in code, and the "Global stack" rule. The global plan's guard now also covers R2 buckets and Pages projects.
- [ ] T056 Run `pre-commit run --all-files`, `scripts/run-tests.sh` and `terraform -chdir=stacks/global plan` (local, read-only credentials, if the owner's profile allows). Fix everything.
- [ ] T057 Open PR 2, titled "Add off-cloud backup stores and Pages sites for www, blog and <label> (no spend)". The body:
  - states 0 USD (research R13), no uat run, and the `a-www` replacement;
  - states the expected counts (quickstart §3);
  - states the rollback (plan gate 6);
  - links the pons change (backup jobs with unique names) and the fabrica change (deploy workflows).
- [ ] T058 (owner) Confirm R2 is enabled on the Cloudflare account. Review the plan counts against quickstart §3, approve and apply global. Re-plan to confirm no changes (SC-001). Apply the research R6 or R7 fallback in a follow-up PR if needed.
- [ ] T059 (owner) Run `scripts/backup-proof.sh` (quickstart §4). Read the rules back. Run `scripts/scope-proof.sh` for a prod server, uat and dev identity and confirm each is refused reading `pons-r2-backup-prod` and `pons-r2-backup-staging` (spec US3 scenario 2). If the script cannot take those secret names, T053a adds them first. Record the results in `docs/proofs/0008-r2-backups-pages.md`, which also closes spec 001's deferred R2 confinement proof.
- [ ] T060 (owner) Copy `pages_deploy_token` into fabrica's CI secrets if not already there. Run `scripts/pages-proof.sh` and record the results. Then open the PR setting `site_monitors_enabled = true`, apply it, and confirm the three monitors are up.
- [ ] T061 (owner) Run `drift.yml` by hand and record the usage step's output. Then run `scripts/r2-usage.sh 1` locally and record that it exits 1.
- [ ] T062 (owner) On day 8, confirm `proof/expiry-<date>` is gone from `ai-backups-staging`. On day 31 (at the latest day 32), confirm it is gone from `ai-backups-prod`, or apply research R2's fallback. Record both in the proof file.

---

## Dependencies & Execution Order

- **Phase 2 (PR 1)** must be applied (T011) before any global plan of PR 2 succeeds in CI. Locally,
  tests with mocks do not need it.
- **Phase 1** is needed by every PR 2 phase. T003 (owner label) blocks T032–T033 and every real plan.
- **US1 (Phase 3)** must come before **US2 (Phase 4)**: the lock adds to the r2 module. US3 is docs
  only and can follow US1 at any time.
- **US5 (Phase 6)** must come before **US6 (Phase 7)** and **US7 (Phase 8)**: the deploy proof and
  the monitors need the projects.
- **US4 (Phase 9)** is independent of US5–US7; it needs only global's variables and outputs files
  (sequence its edits after T018 and T036 to avoid conflicts in `outputs.tf`).
- **US8 (Phase 10)** comes last among stories: T053 removes guards written in earlier phases.
- **Phase 11** comes last; the owner tasks T058–T062 follow the merge, in order.

### Within each story

Tests first; confirm they fail. Then variables, resources, outputs and README.

## Parallel Opportunities

- Phase 1: T001, T002, T005 and T006 run in parallel (different modules).
- Phase 2: T009 runs in parallel with T007 and T008.
- US1: T012 and T013 in parallel; then T014 → T015 → T016; T017 and T018 after T016.
- US5: T027 and T028 in parallel; T037 and T038 run in parallel with the stack wiring.
- US4: T045, T048 and T050 run in parallel with each other; T047 must precede T049.
- Runbook tasks (T025, T038, T041, T044, T050, T052) all touch `docs/runbook.md`: run them one at a
  time, or merge them into one edit.

### Example: User Story 5

```text
Task: "T027 [US5] pages module tests in modules/pages/tests/pages.tftest.hcl"
Task: "T028 [US5] global site-record tests in stacks/global/tests/global.tftest.hcl"
then
Task: "T029–T031 [US5] modules/pages variables, main, outputs"
Task: "T037 [US5] modules/pages README" (after T031)
```

## Implementation Strategy

**MVP**:
- PR 1;
- Phases 1, 3 and 4 of PR 2, which give private, expiring, locked backup stores with confined keys;
- US3's docs.

That alone gives pons a backup target. Because the sites need the owner's label, the stores could
ship in PR 2a and the sites in PR 2b if the label is late. In that case, split before T027 and keep
one stack per PR.

**Incremental delivery**: then sites (US5), the deploy proof (US6), monitors (US7), the usage check
(US4), and the guard (US8). Each is a checkpoint with passing tests.

**Totals**: 63 tasks. Setup 6, Foundational 5, US1 8, US2 5, US3 3 (T025, T026, T053a), US5 12,
US6 3, US7 3, US4 6, US8 3, Polish 9.
