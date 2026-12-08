---

description: "Task list for the prod main database: free managed MySQL in the data network"
---

# Tasks: Prod Main Database — free managed MySQL in the data network

**Input**: Design documents from `specs/006-prod-mysql/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: included, because the spec requires them (User Story 7, FR-020). Test tasks come first in
each story and must fail before their implementation exists.

- Value guarantees are `terraform test` runs, plan only, with mocks.
- What `terraform test` cannot see (`lifecycle`) is trivy check TERRA-OCI-009.

**Organization**: grouped by user story. **Delivery is two PRs in a fixed order** (research R12):

- **PR 1, bootstrap**: Phase 2. Merged and applied first.
- **PR 2, prod**: Phases 1 and 3–10. Merged only after PR 1 is applied.

**Agent rule**: tasks marked **(owner)** are done only by the owner. They are:

- applies, through `apply.yml` or the bootstrap apply, with the reviewed counts;
- uat runs;
- SSH to servers;
- CLI reads with real credentials;
- recording proofs.

Agents run `plan`, tests and checks. They never apply, and never read `*.tfvars`, state, keys or
secret contents (CLAUDE.md; constitution Agent Working Agreements).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US7 from spec.md
- Paths are relative to the repository root

---

## Phase 1: Setup (Shared Infrastructure, PR 2)

**Purpose**: an empty `modules/mysql` that `init` and `validate` accept.

- [X] T001 Create `modules/mysql/` with `versions.tf` (`oracle/oci ~> 9.15`, `hashicorp/random ~> 3.9`, `required_version = "~> 1.15.0"`, no provider block) and empty `main.tf`, `alarm.tf`, `variables.tf`, `outputs.tf`. Follow `modules/access` for layout and header comments. Add a header comment in `main.tf` naming spec 006 and constitution VI/VIII.
- [X] T002 [P] Create `modules/mysql/tests/mysql.tftest.hcl` with `mock_provider "oci"` and `mock_provider "random"`, and a `variables {}` block of valid inputs per contracts/mysql-module.md (fake OCIDs with the right prefixes, `subnet_cidr = "10.10.2.0/24"`). Use `override_resource` for `random_password.admin` with a fixed fake `result`, so later asserts can compare values.
- [X] T003 [P] Update the comment on the `random` provider in `stacks/prod/versions.tf` to name `modules/mysql` as well as `modules/tunnel`. Keep the pin unchanged, so there is no lock-file change.

**Checkpoint**: `terraform -chdir=modules/mysql init -backend=false && terraform -chdir=modules/mysql validate` passes.

---

## Phase 2: Foundational — PR 1, bootstrap (blocks the US5 proofs)

**Purpose**: pons may read `pons-mysql-admin`, and servers can read only `server-*` secrets
(research R8; contracts/prod-and-bootstrap.md PR 1). This is its own PR, applied before PR 2.

- [X] T004 [P] Write failing tests:
  - In `modules/server-identity/tests/` (extend the existing file): assert the policy statement ends with `where target.secret.name = 'server-*'`, and still names the env's compartment path.
  - In `bootstrap/tests/invariants.tftest.hcl`: assert that the `pons` policy statement contains `target.secret.name = 'pons-mysql-admin'`.
- [X] T005 Narrow the server secret rule in `modules/server-identity/main.tf` (data-model.md Changed entities, `modules/server-identity` policy):
  - The statement becomes `Allow dynamic-group ${local.name} to read secret-bundles in compartment ${var.compartment_path} where target.secret.name = 'server-*'`.
  - Update the description and the comment, citing spec 006 research R8 and FR-015.
- [X] T006 Add `"pons-mysql-admin"` to the default of `var.pons_secret_names` in `bootstrap/variables.tf` (data-model.md Changed entities, `var.pons_secret_names`). Add a trailing comment `# spec 006: MySQL admin, read by pons to create databases and users`.
- [X] T007 Regenerate `modules/server-identity/README.md` with `terraform-docs markdown table --output-file README.md modules/server-identity`. Run `scripts/run-tests.sh` and `pre-commit run --all-files`; T004's tests now pass.
- [X] T008 Plan bootstrap through the bootstrap plan workflow on PR 1 and check the counts: 0 to add, policies changed in place (`pons-policy`, and the `prod`, `uat` and `dev` server policies that exist), 0 to destroy. State in the PR body:
  - the server narrowing (closes the read of media and R2 keys by servers);
  - the uat proof plan;
  - rollback by revert;
  - cost 0 USD.
- [X] T009 (owner) Merge PR 1 and run the bootstrap apply with the reviewed counts. If OCI refuses the `'server-*'` condition, use the fallback in research R8 (`any {…}` of the tunnel-token names) and record it in plan.md Complexity Tracking.
- [X] T010 (owner) Run `uat.yml` create from `main`. Confirm `ssh-uat` works, which shows the uat server read `server-uat-tunnel-token` under the narrowed rule. Create `docs/proofs/0006-prod-mysql.md` in the format of `docs/proofs/0005-uat-environment.md`, with part 1 holding this result; T040 extends it. Keep uat up if T049 follows soon; otherwise destroy it.

**Checkpoint**: PR 1 applied; servers read only `server-*`; pons may read `pons-mysql-admin`.

---

## Phase 3: User Story 1 — The main database exists, in prod's private data network, for free (P1) 🎯 MVP

**Goal**: one `MySQL.Free` system, 50 GB, in the data subnet at `10.10.2.20`, with only the `mysql`
NSG. Outputs give the endpoint and the secret id; there is no account but the admin.

**Independent Test**: the prod plan adds the system and changes nothing else. After apply, read
back the shape, storage, subnet, address, NSG and tags (quickstart §4.1).

### Tests for User Story 1

- [X] T011 [P] [US1] In `modules/mysql/tests/mysql.tftest.hcl`, run `db_system_shape` (command = plan). Assert, for the fields in data-model.md Main database:
  - `shape_name == "MySQL.Free"`;
  - `data_storage_size_in_gb == 50`;
  - `is_highly_available == false`;
  - `data_storage[0].is_auto_expand_storage_enabled == false`;
  - `display_name == "prod-mysql"`;
  - `hostname_label == "mysql"`;
  - `admin_username == "dbadmin"`;
  - `subnet_id == var.subnet_id`;
  - `ip_address == cidrhost(var.subnet_cidr, 20)`.

  Fields: `.display_name`, `.shape_name`, `.data_storage_size_in_gb`,
  `.data_storage.is_auto_expand_storage_enabled`, `.is_highly_available`, `.subnet`,
  `.ip_address`, `.hostname_label`, `.admin_username`.
- [X] T012 [P] [US1] In the same file, add validation runs with `expect_failures`:
  - `nsg_ids` with 0 or 2 elements;
  - a `subnet_cidr` that cannot hold host 20 (`10.10.2.0/28`);
  - `host_number = 1`;
  - an `env` of `"staging"`.

  All per contracts/mysql-module.md Inputs.
- [X] T013 [P] [US1] In `modules/mysql/tests/mysql.tftest.hcl`, run `outputs`. Assert:
  - `output.endpoint == { host = "10.10.2.20", port = 3306 }`;
  - `output.admin_secret_id` and `output.id` are set;
  - no output value equals the overridden fake password.
- [X] T014 [P] [US1] In `stacks/prod/tests/prod.tftest.hcl`, add run `mysql_wiring`. Assert:
  - `module.mysql` gets the data subnet;
  - its `nsg_ids` is exactly `[module.network.nsg_ids["mysql"]]`;
  - the prod outputs `mysql_endpoint`, `mysql_admin_secret_id` and `mysql_id` exist (data-model.md Outputs).

### Implementation for User Story 1

- [X] T015 [US1] In `modules/mysql/variables.tf`, declare every input in contracts/mysql-module.md Inputs, with `type`, `description` and the listed `validation`. Defaults: `host_number = 20`, `maintenance_window_start = "sun 05:00"`, `backup_window_start = "04:00"`, `storage_alarm_percent = 70`. There is no input for shape, storage, version, configuration, high availability or password.
- [X] T016 [US1] In `modules/mysql/main.tf`:
  - Add `locals`: `name = "${var.env}-mysql"` and `tags = merge(var.tags, { role = "mysql", managed_by = "terra" })`.
  - Add `resource "oci_mysql_mysql_db_system" "this"` with the fields in data-model.md Main database: `.display_name`, `.compartment`, `.shape_name`, `.data_storage_size_in_gb`, `.data_storage.is_auto_expand_storage_enabled`, `.is_highly_available`, `.availability_domain`, `.subnet`, `.nsg_ids`, `.ip_address`, `.hostname_label`, `.admin_username`, `.admin_password`, `.freeform_tags`.
  - Leave `mysql_version` and `configuration_id` unset (data-model.md Main database `.mysql_version`, `.configuration_id`).
  - Add `customer_contacts { email = var.contact_email }` (`.customer_contacts`, research R10).
  - Leave out the protection, backup and maintenance blocks; they are added in US3.
- [X] T017 [US1] In `modules/mysql/outputs.tf`, add `id`, `endpoint` (`{ host = …ip_address, port = …port }`), `admin_secret_id` and `alarm_ids`, per contracts/mysql-module.md Outputs. Give each a description; none is sensitive-valued.
- [X] T018 [US1] Create `stacks/prod/mysql.tf` with `module "mysql"`, wired per contracts/prod-and-bootstrap.md PR 2:
  - `env = "prod"`, `compartment_id = local.compartment_id`;
  - `availability_domain = local.availability_domains[0]`;
  - `subnet_id = module.network.subnet_ids["data"]`, `subnet_cidr = "10.10.2.0/24"`;
  - `nsg_ids = [module.network.nsg_ids["mysql"]]`;
  - `maintenance_window_start = var.mysql_maintenance_window_start`;
  - `vault = local.vault`, `alarm_topic_id = module.alerts.topic_id`, `contact_email = var.alert_email`;
  - `tags = local.tags`.

  Use the alert-topic module's real output name.
- [X] T019 [US1] In `stacks/prod/outputs.tf`, add a `# --- Main database (spec 006)` section with `mysql_endpoint`, `mysql_admin_secret_id` and `mysql_id` (data-model.md Outputs). Note that changing them needs a linked pons change.

**Checkpoint**: T011–T014 pass; the prod plan (mocked) shows the system with the US1 fields.

---

## Phase 4: User Story 3 — The database cannot be deleted or rebuilt by accident (P1)

**Goal**: deletion protection and a final backup. Provider upgrades are never a change. Upgrades
happen in the window `sun 05:00`.

**Independent Test**: read back protection and the window (quickstart §4.1). TERRA-OCI-009 fails
its fixture. A replacing plan fails the `allow-destroy` guard.

### Tests for User Story 3

- [X] T020 [P] [US3] In `modules/mysql/tests/mysql.tftest.hcl`, run `protection`. Assert, for the fields in data-model.md Main database:
  - `deletion_policy[0].is_delete_protected == true`;
  - `final_backup == "REQUIRE_FINAL_BACKUP"`;
  - `automatic_backup_retention == "RETAIN"`;
  - `backup_policy[0].is_enabled == true`, `retention_in_days == 1`, `window_start_time == "04:00"`;
  - `pitr_policy[0].is_enabled == false`;
  - `mysql_version == null` and `configuration_id == null`.

  Fields: `.deletion_policy`, `.backup_policy`, `.mysql_version`, `.configuration_id`.
- [X] T021 [P] [US3] In the same file, add run `maintenance`:
  - Assert `maintenance[0].window_start_time == "sun 05:00"` (data-model.md Main database `.maintenance.window_start_time`).
  - Add `expect_failures` runs for `"sunday 5am"`, `"sun 24:00"` and `"SUN 05:00"`, against the regex in research R6. The regex is lower-case only, so the plan matches what the provider reports back.
- [X] T022 [P] [US3] Create `.trivy/fixtures/mysql-unprotected/main.tf`, with one `oci_mysql_mysql_db_system` for each deny case, one `oci_mysql_heat_wave_cluster`, one `mysql_user` resource and one `provider "mysql"` block (FR-004), per contracts/mysql-module.md TERRA-OCI-009. Each case is commented with the deny it triggers. Follow the existing `.trivy/fixtures/public-exposure/` layout.

### Implementation for User Story 3

- [X] T023 [US3] In `modules/mysql/main.tf`, add to the DB system (data-model.md Main database `.deletion_policy`, `.backup_policy`, `.maintenance.window_start_time`, `.lifecycle`):
  - `deletion_policy { is_delete_protected = true, final_backup = "REQUIRE_FINAL_BACKUP", automatic_backup_retention = "RETAIN" }`;
  - `backup_policy { is_enabled = true, retention_in_days = 1, window_start_time = var.backup_window_start, pitr_policy { is_enabled = false } }`;
  - `maintenance { window_start_time = var.maintenance_window_start }`;
  - `lifecycle { ignore_changes = [mysql_version, configuration_id, admin_password, availability_domain] }`.

  Comment each block with its reason:
  - rebuild on version change (research R4);
  - `admin_password` not updatable (R7);
  - `maintenance` and `backup_policy` must change in separate PRs (R6).
- [X] T024 [US3] Add `variable "mysql_maintenance_window_start"` to `stacks/prod/variables.tf`: string, default `"sun 05:00"`, the R6 regex validation, and a description that says "UTC, 2-hour window; 06:00 Lagos, Saturday night US (spec 006 clarification)".
- [X] T025 [US3] Create `.trivy/checks/mysql_protected.rego`: `TERRA-OCI-009`, severity CRITICAL, `terraform-raw` selector, with the metadata header of the existing checks. It holds every deny in contracts/mysql-module.md TERRA-OCI-009, each with a message naming the constitution rule.
- [X] T026 [US3] Run `trivy config --config-check .trivy/checks .trivy/fixtures/mysql-unprotected` (the repo's usual flags; see `.trivy/README.md`) and confirm every deny fires, including the `mysql_*` resource and `provider "mysql"` cases (FR-004), then confirm `trivy config .` is clean on the real code.
  - If `lifecycle.ignore_changes` is not visible in the raw input (research R4 verify), drop that deny from the rego.
  - Instead, add `scripts/tests/mysql-lifecycle.test.sh`, which greps `modules/mysql/main.tf` for each of the four names inside `ignore_changes`, and call it from `scripts/run-tests.sh`.
  - Record the outcome in `.trivy/README.md`.
- [X] T027 [P] [US3] Add TERRA-OCI-009 to the list of custom checks in `.trivy/README.md`, with one line on what it guards and the fixture path.

**Checkpoint**: T020–T022 pass, and TERRA-OCI-009 (or its fallback script) fails the fixture and passes the code.

---

## Phase 5: User Story 5 — The admin password exists only in the prod vault (P1)

**Goal**: a generated password, kept in `pons-mysql-admin` and in the database, never an output or
in logs. Rotation has no code change.

**Independent Test**: the plan shows `(sensitive value)` only. After apply, pons reads the version
number and uat gets 404 (quickstart §4.5).

### Tests for User Story 5

- [X] T028 [P] [US5] In `modules/mysql/tests/mysql.tftest.hcl`, run `admin_secret`. Assert, for data-model.md Admin secret `.secret_name` and `.content`:
  - `oci_vault_secret.admin.secret_name == "pons-mysql-admin"`;
  - `jsondecode(base64decode(…secret_content[0].content))` has `username == "dbadmin"` and `password ==` the overridden fake result;
  - the DB system's `admin_password` equals the same value.
- [X] T029 [P] [US5] In the same file, run `password_rules`, without an override, against the real `random` mock. Assert data-model.md Admin password `.length`, `.min_upper`/`.min_lower`/`.min_numeric`/`.min_special` and `.override_special`: `length == 30`, each `min_* == 2`, and `override_special == "-_.!#%+="`.

### Implementation for User Story 5

- [X] T030 [US5] In `modules/mysql/main.tf`, add `resource "random_password" "admin"` with the fields of data-model.md Admin password: `.length`, `.min_upper`, `.min_lower`, `.min_numeric`, `.min_special`, `.override_special`. Add a comment: rotation is `apply.yml replace = module.mysql.random_password.admin`, then the pons playbook (runbook `mysql-admin-rotate`, research R7).
- [X] T031 [US5] In `modules/mysql/main.tf`, add `resource "oci_vault_secret" "admin"` with data-model.md Admin secret `.secret_name`, `.vault / key`, `.content`, `.description` and `.freeform_tags`:
  - `compartment_id`, `vault_id` and `key_id` from `var.vault`;
  - `secret_content { content_type = "BASE64", content = sensitive(base64encode(jsonencode({ username = "dbadmin", password = random_password.admin.result }))) }`;
  - follow `modules/access/main.tf` `oci_vault_secret.ci`.

  Set the DB system's `admin_password = random_password.admin.result`.
- [X] T032 [US5] Run `scripts/run-tests.sh`, and `terraform -chdir=modules/mysql test -verbose` (which prints the mocked plans), and grep both outputs for the overridden fake password. It must not appear; sensitive values print as `(sensitive value)`. Confirm the credential-leak regex in `scripts/run-tests.sh` needs no new prefix.

**Checkpoint**: T028–T029 pass; no output or plan text shows the password.

---

## Phase 6: User Story 6 — The owner is warned before the fixed storage fills (P2)

**Goal**: a WARNING alarm at 70% of 50 GB on `prod-alerts`, with its runbook entry.

**Independent Test**: after apply, `oci monitoring alarm list` shows `prod-mysql-storage` as
specified (quickstart §4.6).

### Tests for User Story 6

- [X] T033 [P] [US6] In `modules/mysql/tests/mysql.tftest.hcl`, run `storage_alarm`. Assert data-model.md Storage alarm `.display_name`, `.namespace`, `.query`, `.severity`, `.pending_duration / repeat`, `.destinations` and `.body`:
  - `display_name == "prod-mysql-storage"`;
  - `namespace == "oci_mysql_database"`;
  - the query contains the DB system's id and ends with `> 70`;
  - `severity == "WARNING"`;
  - `destinations == [var.alarm_topic_id]`;
  - the body contains `docs/runbook.md#mysql-storage`.

  Add an `expect_failures` run for `storage_alarm_percent = 99`.

### Implementation for User Story 6

- [X] T034 [US6] In `modules/mysql/alarm.tf`, add `resource "oci_monitoring_alarm" "storage"` with data-model.md Storage alarm `.display_name`, `.namespace`, `.query`, `.severity`, `.pending_duration / repeat`, `.destinations`, `.body` and `.freeform_tags`:
  - `compartment_id` and `metric_compartment_id` from `var.compartment_id`;
  - `message_format = "ONS_OPTIMIZED"`, `is_enabled = true`;
  - follow `modules/server/alarms.tf`.

  Add a comment: the metric name is to be verified at first apply, and the fallback is in research R9.
- [X] T035 [US6] Add `## mysql-storage` to `docs/runbook.md` (contracts/prod-and-bootstrap.md Runbook entries): Alert, Means, Do. The Do steps are:
  - see schema sizes through pons;
  - clean up;
  - otherwise write an ADR to move to a paid shape (constitution II/XI).

  Say that the free system cannot grow.

**Checkpoint**: T033 passes; the runbook anchor exists.

---

## Phase 7: User Story 2 — Only the prod app and workers servers can connect (P1)

**Goal**: 3306 reachable only from `db-client` members. This reuses spec 003's rule unchanged.

**Independent Test**: the greeting check from `app` and `workers` (quickstart §4.2).

### Tests for User Story 2

- [X] T036 [P] [US2] In `stacks/prod/tests/prod.tftest.hcl`, extend `mysql_wiring` (T014). Assert:
  - the `mysql` NSG's only ingress rule has source type `NETWORK_SECURITY_GROUP` and port 3306, with source `db-client` (data-model.md Unchanged entities);
  - both `app` and `workers` in `var.servers` have `db_client = true`.

### Implementation for User Story 2

- [X] T037 [US2] No code change: spec 003's `mysql-from-db-client` rule and spec 004's memberships already do this. Confirm by reading `modules/network/main.tf` and `stacks/prod/main.tf`, and say so in the PR body.
- [X] T038 [P] [US2] Add `## mysql-unreachable` to `docs/runbook.md`:
  - check the system state;
  - check the `mysql` and `db-client` NSGs and the server's membership;
  - run the greeting check from `app` (the quickstart §4.2 command);
  - look at the provider's work requests.

**Checkpoint**: T036 passes.

---

## Phase 8: User Story 4 — uat, dev and the internet cannot reach the database (P1)

**Goal**: no path from uat, dev or the internet. This is proved on the real system.

**Independent Test**: quickstart §4.3 and §4.4.

### Tests for User Story 4

- [X] T039 [P] [US4] Run `trivy config .` and confirm TERRA-OCI-002/003/005 (no public IP, no internet gateway, no peering) still pass with `modules/mysql` included. Add nothing new: the existing checks cover FR-012.

### Implementation for User Story 4

- [X] T040 [US4] Extend `docs/proofs/0006-prod-mysql.md`, created in T010. If PR 2 is written before T010 runs, create it here in the same format, with part 1 left empty for T010:
  - part 2, the rows of quickstart §4.1–4.7, with empty Result columns;
  - part 3, "later" rows: the first provider upgrade with drift empty, and the dev test in the dev brief.

---

## Phase 9: User Story 7 — Tests prove the guards without touching the cloud (P1)

**Goal**: every guard in FR-020 is covered, and each removal breaks a test (SC-008).

**Independent Test**: `scripts/run-tests.sh` passes; each guard removed on a scratch branch fails a test.

- [X] T041 [US7] In `modules/mysql/tests/mysql.tftest.hcl`, run `tags`. Assert that the DB system, the secret and the alarm each carry `env`, `role == "mysql"`, `stack` and `managed_by == "terra"` (data-model.md Main database `.freeform_tags`, Admin secret `.freeform_tags`, Storage alarm `.freeform_tags`).
- [X] T042 [US7] Run `scripts/run-tests.sh` and `pre-commit run --all-files`; all pass. Regenerate `modules/mysql/README.md` and `stacks/prod/README.md` with terraform-docs.
- [X] T043 [US7] SC-008 sweep (local only, not committed). Remove each guard one at a time and confirm a failing test or trivy deny each time, then restore:
  - deletion protection;
  - one name from `ignore_changes`;
  - the single-NSG rule;
  - a tag;
  - the 70% threshold;
  - set `mysql_version`.

  List the results in the PR body.

---

## Phase 10: Polish, PR 2 and owner steps

- [X] T044 [P] Add `## mysql-admin-rotate` and `## mysql-maintenance` to `docs/runbook.md`, per contracts/prod-and-bootstrap.md Runbook entries.
  - `mysql-admin-rotate`: the two steps; no person reads a value; unavailable until pons ships the rotation playbook.
  - `mysql-maintenance`: `sun 05:00` UTC = 06:00 Lagos / Saturday night US; how to change it; `maintenance` and `backup_policy` changes go in separate PRs.
- [X] T045 [P] Update `terra Infrastructure Repository Build Guide.md`, per contracts/prod-and-bootstrap.md PR 2:
  - Accounts item 4: no MySQL password in the password manager;
  - the credentials table row for the MySQL admin password: generated by terra, prod vault `pons-mysql-admin`;
  - the Secrets paragraph;
  - the mysql module row (inputs and outputs from contracts/mysql-module.md; alarm in the module);
  - the handover table: `mysql_endpoint`, `mysql_admin_secret_id`, `mysql_id`;
  - build-order item 7: link spec 006.
- [X] T046 [P] Update the "Current state" paragraph in `CLAUDE.md`: spec 006 in code (`modules/mysql`, `stacks/prod/mysql.tf`, TERRA-OCI-009, servers narrowed to `server-*` secrets). Owner steps: the bootstrap apply, the prod apply and the proofs. Note the linked pons work: databases and users, `mysqld_exporter`, the rotation playbook.
- [X] T047 Open PR 2, titled "Add the prod main database (free MySQL, 50 GB, deletion-protected, 0 USD)". Its body covers:
  - plan counts `4 to add, 0 to change, 0 to destroy`;
  - cost 0 USD;
  - uat test: not required (no server-level change);
  - rollback: revert with `allow-destroy` only while it is empty; protection blocks it after that;
  - the linked pons changes;
  - the T043 results.

  Confirm the `allow-destroy` guard reports nothing destroyed or replaced.
- [X] T048 (owner) Before merging, check the tenancy for an existing free MySQL system (only one is allowed): `oci mysql db-system list --compartment-id <tenancy and each ai/* compartment> --query 'data[?"shape-name"==`MySQL.Free`]'`. If one exists, stop: adopt it with an `import` block in a follow-up to PR 2 (constitution I), or delete it if unused. Otherwise, merge PR 2 and start `apply.yml` with root `prod` and counts `4/0/0`. If the apply fails on a verify item (research R2, R5, R9, R10), apply that item's fallback in a follow-up PR and note it in research.md.
- [ ] T049 (owner) Run quickstart §4.1–4.7 and fill in `docs/proofs/0006-prod-mysql.md`:
  - settings read back;
  - the greeting from `app` and `workers`;
  - a timeout from `uat-uat` (recreate uat if T010 destroyed it, then destroy it);
  - no public address, the NSG rule, and no DRG or peering;
  - pons reads version `1` and uat gets 404;
  - the alarm listed;
  - the next prod plan empty.

  Commit the proof by PR ("Record the prod database proofs (no live change)").
- [ ] T050 (owner) After the first Oracle maintenance in the window, note its date and an empty `drift.yml` result in the proof's part 3 (SC-001).

---

## Dependencies & Execution Order

- **Phase 2 (PR 1)** is independent of Phase 1 and can be built in parallel. It must be **applied**
  (T009) before PR 2 merges, so the pons read works from the first prod apply, and before the US5
  proof (T049).
- **Phase 1** → US1 (Phase 3) → US3 (Phase 4) → US5 (Phase 5) → US6 (Phase 6). All edit
  `modules/mysql/main.tf` and its test file in turn, so they run in sequence. US5 touches the DB
  system's `admin_password`, which US1 creates.
- **US2 (Phase 7)** and **US4 (Phase 8)** need only US1's wiring, so they can run in parallel with
  US3–US6. They are mostly tests, a runbook entry and the proof template.
- **US7 (Phase 9)** needs Phases 3–8 done.
- **Phase 10** needs everything; T048–T050 are owner steps after merge.

Story completion order: US1 → US3 → US5 → US6, with US2 and US4 alongside, then US7.

## Parallel Examples

- **Setup**: T002 and T003 together, after T001.
- **PR 1 alongside PR 2 Setup**: T004–T008 while T001–T003 run.
- **US1 tests**: T011, T012, T013 and T014 (two files; the module-test runs are independent blocks
  and can be written apart, then merged).
- **US3**: T020, T021 and T022 together; T027 alongside T023–T025.
- **Docs**: T035, T038 and T044 touch different sections of `docs/runbook.md`; write them in one
  sitting to avoid conflicts. T045 and T046 are in parallel.

## Implementation Strategy

- **MVP**: Phase 1, Phase 3 (US1) and Phase 4 (US3). A protected database in the right place, never
  rebuilt. US3 is part of the MVP because an unprotected main database must never be applied: do
  not apply before Phase 4 is done.
- **Then**: US5 (password) and US6 (alarm). Both are required in the same change (constitution VII,
  X), so PR 2 is not opened without them.
- **Then**: US2 and US4 tests and proofs, the US7 sweep, and Phase 10.
- **One apply per PR**: PR 1 (bootstrap) → proof → PR 2 (prod) → proofs. Never `-target`, never
  partial applies.
