# Research: Prod Main Database — free managed MySQL in the data network

This file resolves every unknown in the plan's Technical Context. Sources are the `oracle/oci`
provider's documentation for `oci_mysql_mysql_db_system` (read 2026-12-08), Oracle's MySQL HeatWave
documentation, and this repository's code (specs 001–005). Items marked **verify** are decisions
here that rest on a provider or service detail the first `plan` or apply confirms. Each has a
fallback that needs no spec change.

## R1 — Where the database lives in code

- **Decision**: a new module `modules/mysql`, called once from `stacks/prod/mysql.tf`. The module
  holds the password, the database system, the vault secret and the storage alarm.
- **Rationale**: constitution V (stacks only wire modules). The build guide already lists a `mysql`
  module. Keeping the alarm in the same module follows spec 004, where alarms live with the server,
  so the alarm cannot be forgotten (constitution X).
- **Alternatives rejected**:
  - a separate `monitoring` module for the alarm: spec 004 already moved away from it;
  - resources directly in the stack: breaks constitution V.

## R2 — Shape, storage and placement (FR-001, FR-002, FR-005)

- **Decision**:
  - `shape_name = "MySQL.Free"`, `data_storage_size_in_gb = 50`, `is_highly_available = false`;
  - `data_storage { is_auto_expand_storage_enabled = false }`, stated explicitly so a later edit is
    visible;
  - `subnet_id` = prod's `data` subnet, `nsg_ids = [mysql]` only;
  - `availability_domain` = the first of the region's sorted ADs (the same lookup servers use);
  - no `oci_mysql_heat_wave_cluster`, no `rest`, no `read_endpoint`, no `database_management`
    (constitution IX: no provider-only features).
- **Rationale**: these are the free system's fixed values (build guide, Oracle's Always Free
  guide). A HeatWave cluster, REST endpoint or read endpoint would add provider-only features or
  cost.
- **verify**: the free shape accepts the explicit `data_storage` block with auto-expand off.
  Fallback: omit the block, and keep the test that asserts auto-expand is not on.

## R3 — A fixed address (FR-003)

- **Decision**: `ip_address = cidrhost(data_subnet_cidr, 20)` = `10.10.2.20`, the address the build
  guide uses. `hostname_label = "mysql"`.
- **Rationale**: pons and the apps need a stable host. The provider marks `ip_address` as not
  updatable, so it is set once at creation and never changes while the system exists. `.20` is
  free today: the only address in use in the data subnet is `workers` at `10.10.2.35` (proof
  0004). Servers created later get DHCP addresses, which OCI never hands out while `.20` is taken.
- **Alternatives rejected**: letting OCI pick an address. It would also be stable, but not
  predictable before the apply, and the guide and pons expect `.20`.

## R4 — Never rebuilt by the provider's upgrades (FR-007)

- **Decision**: `mysql_version` is never set, and
  `lifecycle { ignore_changes = [mysql_version, configuration_id, admin_password, availability_domain] }`.
  `configuration_id` is not set either, so the shape's default configuration applies.
- **Rationale**: the provider marks `mysql_version` as not updatable, so a difference forces a
  rebuild, and Oracle upgrades free systems on its own (build guide). `configuration_id` changes
  when Oracle moves the default configuration. `admin_password` is not updatable either (R7).
  `availability_domain` is not updatable, and ignoring it means a change in the region's AD list
  can never propose a rebuild. Constitution VI requires `ignore_changes` here.
- **How it is tested**: `terraform test` cannot see `lifecycle`. A new trivy custom check
  `TERRA-OCI-009` (`.trivy/checks/mysql_protected.rego`, `terraform-raw` input, the format of
  checks 001–007) fails when any `oci_mysql_mysql_db_system`:
  - sets `mysql_version`;
  - lacks any of the four names in `ignore_changes`;
  - has deletion protection off or missing.

  It also fails on any `oci_mysql_heat_wave_cluster`. A fixture under `.trivy/fixtures/` proves
  the check fires.
- **Settled at implementation (2026-12-08)**: trivy's `terraform-raw` input has no nested blocks
  (`.trivy/README.md`), so it cannot see `lifecycle` or `deletion_policy`. The fallback is used:
  - `scripts/tests/mysql-lifecycle.test.sh` (awk and grep, with its own self-test) checks the four
    `ignore_changes` names, and `scripts/run-tests.sh` runs it;
  - deletion protection is asserted by `modules/mysql/tests`;
  - TERRA-OCI-009 keeps the top-level denies: `mysql_version`, HeatWave cluster, `mysql_*`
    resources, and `provider "mysql"`.

## R5 — Deletion protection and backups (FR-006, FR-009, FR-010)

- **Decision**:
  - `deletion_policy { is_delete_protected = true, final_backup = "REQUIRE_FINAL_BACKUP", automatic_backup_retention = "RETAIN" }`;
  - ~~`backup_policy { … }`~~: **dropped after the first prod apply (2026-12-08)**. Oracle returned
    `400-InvalidParameter … Cannot specify backup policy with 'CreateDbSystem' operation for an
    Always Free DB system`. No backup policy is set; the free system keeps its own automatic
    backups, which is the R5 fallback.
- **Rationale**:
  - Protection is on at the provider, as constitution VI requires. A final backup and retained
    backups mean a deliberate deletion still leaves a copy.
  - Backups run at 04:00 UTC, so they finish before the 05:00 maintenance window (R6).
  - Point-in-time recovery is left off: it is not part of the free system's documented offer.
- **CI guard**: the `allow-destroy` guard in `plan.yml` is unchanged. Any plan line saying
  "will be destroyed" or "must be replaced" for the database blocks the PR.
- **Cost note**: retained backups after a deliberate deletion could bill. Deletion already needs
  the `allow-destroy` label, and its PR must state the cost (constitution II).
- **verify**: the free shape accepts `retention_in_days = 1`, PITR off, and deletion protection.
  The Always Free page could not be read this session.
  - Fallback for retention and PITR: the values the free shape accepts, recorded in the proof.
  - Fallback for deletion protection: if the free system refuses it, stop and amend the spec,
    because constitution VI requires it.

## R6 — Maintenance window (FR-008, clarified)

- **Decision**: `maintenance { window_start_time = var.maintenance_window_start }`, with a prod
  input defaulting to `"sun 05:00"`.
  - The provider's format is `{day-of-week} {time-of-day}`, UTC, and the window lasts 2 hours.
  - The input is validated with the regex `^(mon|tue|wed|thu|fri|sat|sun) ([01][0-9]|2[0-3]):[0-5][0-9]$`.
  - `maintenance_schedule_type`, `version_preference` and `version_track_preference` keep their
    defaults (REGULAR, OLDEST, FOLLOW).
- **Rationale**: the spec clarification chose Sunday 05:00 UTC. That is 06:00 in Lagos and late
  Saturday night in the US. Keeping the defaults is the smallest choice (constitution XI).
- **Alternative rejected**: `version_track_preference = LONG_TERM_SUPPORT`. It is not needed to
  prevent rebuilds, which R4 handles, and it adds a setting to verify on the free shape.
- **Constraint**: the provider refuses to change `maintenance` and `backup_policy` in the same
  request. Setting both at creation is fine. A later change to either goes in its own PR, and the
  runbook entry `mysql-maintenance` says so.

## R7 — Admin password: generated, in the vault, never handled (FR-013–FR-016)

- **Decision**:
  - `random_password` in the module: length 30, at least 2 each of upper, lower, digit and special,
    with `override_special = "-_.!#%+="`.
  - The provider's rule is 8–32 characters, with a digit, a lower-case, an upper-case and a special
    character. The special set avoids quotes, `@`, `/`, `:` and `$`, which break connection
    strings and shells.
  - `admin_username = "dbadmin"`, fixed in the module.
  - The same value goes to `admin_password` and to the vault secret `pons-mysql-admin`, with
    content `{"username": "dbadmin", "password": "…"}` as base64 JSON, the shape of
    `pons-access-ci`.
- **Rationale**:
  - The value never passes through a person, a GitHub secret or tfvars.
  - `random_password.result` is sensitive, so plans and PR comments show `(sensitive value)`.
  - It is held in state, which is private and versioned (constitution VII). The spec accepts this
    (FR-014).
- **Write-only arguments**: the provider documents no write-only `admin_password_wo` and no
  vault-secret option for the admin password. An ephemeral password therefore cannot reach the
  database. **Revisit** when the provider adds one.
- **Rotation without a rebuild (FR-016)**: the provider marks `admin_password` as not updatable, so
  changing it in Terraform would force a rebuild. That is why `admin_password` is in
  `ignore_changes` (R4), and why rotation is split in two:
  1. The owner starts `apply.yml` on prod with
     `replace = module.mysql.random_password.admin` (the `access-token-rotate` pattern, no code
     change). The vault secret gets a new CURRENT version, the old one becomes PREVIOUS, and the
     database is untouched because the password is ignored.
  2. pons's rotation playbook logs in with the PREVIOUS version and runs `ALTER USER` to set the
     CURRENT one. Changing a password inside MySQL is pons's side of the boundary (constitution
     VIII).

  No person sees either value. This needs a **linked pons change** (the rotation playbook). Until
  it exists, the runbook says rotation is not available, which is acceptable because nothing
  requires a rotation on day one.
- **Alternatives rejected**:
  - a `keepers` rotation counter: a code change, against constitution VII's "rotatable without
    code changes";
  - letting Terraform change `admin_password`: forces a rebuild;
  - a GitHub secret: a person would handle it, against the spec.
- **verify**: whether `admin_password` is truly ForceNew. The docs lack the "Updatable" mark. If it
  turns out to be updatable, the design stays the same, because ignoring it is still safe and the
  rotation still never risks a rebuild.

## R8 — Who can read `pons-mysql-admin` (FR-015, SC-005)

- **Decision**: add `pons-mysql-admin` to `var.pons_secret_names` in bootstrap. Its `pons-*`
  validation accepts it, and pons's rule
  `read secret-bundles in compartment ai:prod where any {target.secret.name = …}` gains the name.
  Nothing else in bootstrap changes.
- **Who else can read it** (stated, not changed):
  - The everyday CI credentials (`terraform-ci` and `terraform-ci-plan`) already manage or read
    `secret-family` in `ai:prod`. They also hold the state, which contains the value anyway.
  - **Found in code**: `modules/server-identity` lets `prod-servers` (every instance in `ai:prod`)
    read every secret bundle in the compartment. As written, `app` and `workers` could read
    `pons-mysql-admin`, and today the media and R2 keys too, against FR-015.
- **Decision (servers)**: narrow the rule in `modules/server-identity` to
  `… read secret-bundles in compartment <env> where target.secret.name = 'server-*'`.
  - The tunnel tokens are named `server-<role>-tunnel-token`, so a new server in the servers map
    still needs no bootstrap change (constitution V).
  - The same module serves uat and dev, so their servers are narrowed the same way.
  - This repository already uses a trailing-wildcard condition (`target.object.name = '*.lock'` in
    the plan lock rule). **verify** that a leading-text wildcard (`'server-*'`) matches the same
    way. Fallback: `any {target.secret.name = 'server-app-tunnel-token', …}`, built in bootstrap
    from the env's role list. A new role then needs a one-name bootstrap change, recorded in
    Complexity Tracking.
  - Because this changes what servers can read at boot, the bootstrap PR is proved with a uat run:
    the uat server must still read its tunnel token at first boot and connect. The running prod
    servers are not affected: they read their tokens once, at first boot, and keep them on disk
    (spec 004). A token rotation re-read is covered by runbook `tunnel-token-rotate` and uses the
    same `server-*` names.
  - uat, dev and their servers have rights only in their own compartments (spec 001, 005).
- **SC-005 reading**: the "other identities" that must be refused are people, uat and dev
  identities, and servers. The terra CI credentials that write the secret are its creators, not
  readers in the spec's sense. This is recorded in the plan's Complexity Tracking.

## R9 — Storage alarm (FR-017, FR-018)

- **Decision**: `oci_monitoring_alarm` `prod-mysql-storage` with:
  - namespace `oci_mysql_database`;
  - query `DbVolumeUtilization[5m]{resourceId = "<db id>"}.max() > 70`;
  - severity `WARNING`, pending duration `PT5M`, repeat `PT24H`;
  - destination `prod-alerts`, body naming `docs/runbook.md#mysql-storage`;
  - the four tags.

  This follows the server module's alarm form (spec 004).
- **verify**: the metric name and unit. The metrics page could not be read this session.
  `DbVolumeUtilization` (percent) is the documented MySQL HeatWave storage metric. Fallback: the
  storage-percent metric the namespace lists at the first plan or apply, read with
  `oci monitoring metric list --namespace oci_mysql_database`, with the same threshold. The everyday
  credentials already have `alarms` and `metrics` in prod.

## R10 — Maintenance and incident notices from Oracle

- **Decision**: `customer_contacts { email = var.alert_email }`.
- **Rationale**: Oracle sends upgrade and maintenance notices for the system to these contacts. It
  is free and uses the owner email the stack already has. It is not an alarm, so it needs no
  severity.
- **verify**: the free shape accepts customer contacts. Fallback: drop the block, since the alarm
  and the Oracle account emails still reach the owner.

## R11 — Proofs that need no password (FR-021)

- **Decision**: all proofs go in `docs/proofs/0006-prod-mysql.md`.
  - **Connect**: from `app` and from `workers`, over Access SSH, run
    `timeout 5 bash -c 'exec 3<>/dev/tcp/10.10.2.20/3306; head -c 128 <&3' | strings`. MySQL sends
    its greeting, including its version, before any login. Seeing the greeting proves the network
    path and the service. Nothing is installed and no password is used.
  - **uat refused**: create uat with `uat.yml`, run the same command on `uat-uat`, and expect a
    timeout. Prod's 10.10.0.0/16 is not routed from uat; uat's NAT sends it to the internet, where
    a private address goes nowhere. Then destroy uat.
  - **Outside refused**: read the system back with the OCI CLI and confirm it has no public
    address. Read the `mysql` NSG and confirm its only ingress rule comes from `db-client`. Read
    prod's route tables and gateways and confirm there is no DRG, peering or internet gateway.
    TERRA-OCI-003/005 already guard the last part.
  - **Protection on**: `oci mysql db-system get` → `deletion-policy.is-delete-protected = true`,
    `final-backup = REQUIRE_FINAL_BACKUP`, and the maintenance window `sun 05:00`.
  - **pons can read**: with the pons credential, run `get-secret-bundle-by-name` and print only the
    version number (`--query 'data."version-number"'`), never the content.
  - **uat cannot read**: with the uat credential, the same call returns 404.
- **dev**: proved structurally now (no peering or route). The live test is part of the dev brief
  (spec FR-021, User Story 4).

## R12 — Delivery order

- **Decision**: two PRs.
  1. **bootstrap**: `pons-mysql-admin` in `pons_secret_names`, and the servers' secret rule
     narrowed to `server-*` (R8). It is applied by the owner through the bootstrap apply and proved
     by a uat run.
  2. **prod**: `modules/mysql`, `stacks/prod/mysql.tf`, outputs, tests, TERRA-OCI-009, runbook,
     guide and CLAUDE.md. Applied through `apply.yml`, and expected to add 4 resources:
     `random_password`, the DB system, the vault secret and the alarm.
- **Rationale**: one stack per PR (CLAUDE.md). bootstrap goes first so that pons can read the
  secret the moment it exists, and the pons proof can run right after the prod apply. Neither PR
  depends on the other to plan.
- **Timing**: creating a DB system takes 15–30 minutes, and the provider's default create timeout is
  1 hour. `apply.yml`'s job timeout is 90 minutes (checked), so it needs no change.
