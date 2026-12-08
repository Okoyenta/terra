# Feature Specification: Prod Main Database — free managed MySQL in the data network

**Feature Branch**: `006-prod-mysql`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Provide the company's main database as the free managed MySQL service
in production's private data network, reachable only by the prod app and workers servers. It must
be protected against deletion. It must never be rebuilt because the provider upgrades its version
or configuration, and upgrades happen in a maintenance window the owner chooses. Only the admin
account is created here. The admin password is generated automatically, stored in the prod secret
store and never handled by a person, and the configuration tool is given read access to that one
secret so it can create the databases and users. A storage alarm warns at 70% of the fixed 50 GB.
Tests and checks after apply prove that deletion protection is on, that prod servers can connect,
and that uat, dev and anything outside the network cannot. The cost is zero."

## Clarifications

### Session 2026-12-08

- Q: Which weekly day and time should the maintenance window start, for customers in Nigeria and
  the US? → A: Sunday 05:00 UTC, the quietest slot both share: early Sunday morning in Lagos, late
  Saturday night in the US (FR-008).

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (the database, its admin secret, its alarm, its outputs). `bootstrap` gains one name in the list of prod secrets pons may read (`pons-mysql-admin`), and the servers' secret-read rule is narrowed to their own tunnel tokens (`server-*`), because today every server in an environment can read all of its secrets, which FR-015 forbids for the admin secret (plan research R8). No other right changes: the everyday prod credential already manages managed MySQL, secrets and alarms in prod (spec 001). `global`, `uat` and `dev` are unchanged. |
| Resources added | In prod: 1 managed MySQL database system on the free shape (fixed 50 GB storage, standalone), in the data subnet, in the `mysql` security group only, with deletion protection on; 1 secret `pons-mysql-admin` in the prod vault holding the generated admin password; 1 storage alarm (warning at 70%) on the `prod-alerts` topic; outputs for the database endpoint and the admin secret's id. |
| Resources changed | None. The network, its `mysql` and `db-client` security groups and the servers' memberships already exist (specs 003, 004) and are reused unchanged. |
| Monthly cost | 0 USD. The managed MySQL free system (one per tenancy, home region, 50 GB storage and its automatic backups), one vault secret, one alarm and the notification topic are inside the free allowances. Nothing in this brief can grow past them: the free system's storage cannot be enlarged. |
| uat test required | Not for the database: no server, image, boot step, server module or network rule changes. The bootstrap change narrows what servers may read at boot, so it is proved by a uat run (the uat server still reads its tunnel token). A uat run is also used after apply, as a proof, to show uat cannot reach the database (User Story 4). |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The main database exists, in prod's private data network, for free (Priority: P1)

The company's apps, Keycloak and Kill Bill need one main database. The owner gets it as the free
managed MySQL service, placed in prod's private data subnet with no public address. Only one admin
account exists when terra is done; pons creates every database and user afterwards. The database's
address and the admin secret's id are handed to pons as outputs.

**Why this priority**: Every app milestone after this one stores its data here; pons cannot create
databases until it exists.

**Independent Test**: Plan the prod stack and confirm it adds exactly one database system, one
secret, one alarm and the generated password, and changes nothing else. After the apply, read the database back and confirm
the free shape, 50 GB storage, the data subnet, no public address, the `mysql` security group only,
the required tags, and outputs for the endpoint and the secret id.

**Acceptance Scenarios**:

1. **Given** prod's network from spec 003, **When** the prod stack is applied, **Then** one managed
   MySQL system exists on the free shape with 50 GB storage, in the data subnet, with no public
   address, attached to the `mysql` security group and no other.
2. **Given** terra's code, **When** it is checked, **Then** the only account it defines is the
   admin account, and it holds no MySQL database, user or grant resource and no MySQL provider.
   This is checked in code because listing accounts inside MySQL would need the password, which
   no person handles.
3. **Given** the apply finishes, **When** the prod outputs are read, **Then** they give the
   database's private address and port and the admin secret's id, and never the password.
4. **Given** the database exists, **When** the plan runs again with no change, **Then** it shows no
   change.

---

### User Story 2 - Only the prod app and workers servers can connect (Priority: P1)

The database accepts connections only from servers that are members of the `db-client` security
group: today `app` and `workers`. Nothing else in prod's network, nothing in uat or dev, and nothing
on the internet can open a connection to it.

**Why this priority**: The database holds the business's data; isolation from uat, dev and the
internet is a constitutional rule (III, IV).

**Independent Test**: After the apply, from each of `app` and `workers`, open a connection to the
database's address on the MySQL port and confirm the server answers with its MySQL greeting (no
login is needed, so no person handles the password). The isolation half is User Story 4.

**Acceptance Scenarios**:

1. **Given** `app` or `workers`, **When** it opens a connection to the database's address and port,
   **Then** the connection succeeds and the database answers with its MySQL greeting.
2. **Given** the database's security group, **When** its rules are read, **Then** the only inbound
   rule admits the MySQL port from the `db-client` group, and no rule admits any address range.
3. **Given** the database's subnet, **When** its subnet-wide rules are read, **Then** they admit
   nothing (spec 003's emptied default list still holds).

---

### User Story 3 - The database cannot be deleted or rebuilt by accident (Priority: P1)

The database is protected against deletion at the provider, and any plan that would delete or
replace it is blocked unless the change is deliberately labelled. When Oracle upgrades the MySQL
version or its configuration on its own schedule, terra does not notice it as a change and never
proposes rebuilding the database. Upgrades happen only in a weekly maintenance window the owner
chooses.

**Why this priority**: Rebuilding or deleting the main database loses data; the provider's
automatic upgrades are the most likely trigger, and would otherwise show up in the weekly drift
check as a replacement.

**Independent Test**: After the apply, read the database's deletion setting back and confirm
protection is on and its maintenance window is the owner's chosen slot. Tests on the planned
configuration show that a different version or configuration reported by the provider produces no
planned change, and that no version is set in code. A plan that would replace the database fails
the `allow-destroy` guard.

**Acceptance Scenarios**:

1. **Given** the database exists, **When** its deletion settings are read, **Then** deletion
   protection is on, and a final backup is kept if it is ever deleted.
2. **Given** Oracle has upgraded the MySQL version or changed its configuration, **When** the prod
   plan or the weekly drift check runs, **Then** it shows no change to the database.
3. **Given** the code, **When** it is reviewed or tested, **Then** no MySQL version is set anywhere.
4. **Given** the database exists, **When** its maintenance settings are read, **Then** the window
   starts at the owner's chosen weekly day and time, which is a single input the owner can change.
5. **Given** a change that would delete or replace the database, **When** its plan runs on a pull
   request without the `allow-destroy` label, **Then** the pipeline blocks it.

---

### User Story 4 - uat, dev and the internet cannot reach the database (Priority: P1)

A throwaway uat server, the future dev server and any host on the internet have no path to the
database. The proof is made after apply against the real database, not only in tests.

**Why this priority**: Environment isolation is the point of separate networks; it has to be
proved on the real resource, once, and recorded.

**Independent Test**: Create a uat server with the uat workflow, try to connect from it to the
database's address on the MySQL port, confirm it times out, then destroy uat. From outside the
cloud (the owner's laptop), confirm the database has no public address and its private address is
unreachable. Confirm no peering, gateway or route connects prod's network to uat or dev.

**Acceptance Scenarios**:

1. **Given** a uat server created by the uat workflow, **When** it tries to connect to the
   database's address and port, **Then** the attempt fails (no route), and the result is recorded.
2. **Given** a host on the internet, **When** it looks for a way in, **Then** the database has no
   public address and no rule admits traffic from outside prod's network.
3. **Given** prod's network, **When** its gateways, peerings and route tables are read, **Then**
   none leads to uat's or dev's network, so a dev server built later has no path either.
4. **Given** the dev stack is built later, **When** its brief is proved, **Then** it repeats the
   connection test from the dev server (recorded there; dev does not exist yet).

---

### User Story 5 - The admin password exists only in the prod vault (Priority: P1)

terra generates the admin password itself, stores it as the secret `pons-mysql-admin` in the prod
vault, and gives the database the same value. No person types, copies or sees it. pons, the
configuration tool, is given read access to that one secret by name so it can log in as admin and
create the databases and users. Nothing else gains access to it.

**Why this priority**: A password a person handles ends up in a chat, a laptop or a commit; keeping
it machine-only removes that risk and lets pons do its job without the owner in the loop.

**Independent Test**: After the apply, confirm the secret exists in the prod vault and that its id
is the output. Confirm the plan, the pull-request comment and the CI logs never show the password.
Confirm pons's read right lists `pons-mysql-admin` and that no uat or dev identity, and no server,
can read it.

**Acceptance Scenarios**:

1. **Given** the apply runs, **When** the password is created, **Then** it is generated randomly,
   meets the provider's password rules, is stored in `pons-mysql-admin` and is set as the admin
   password, with no person involved.
2. **Given** the plan, its pull-request comment and the CI logs, **When** they are read, **Then**
   the password does not appear in any of them.
3. **Given** pons's identity, **When** it reads `pons-mysql-admin`, **Then** it succeeds; **Given**
   uat or dev identities or any server, **When** they try, **Then** they are refused.
4. **Given** the password must be rotated, **When** the owner follows the runbook, **Then** a new
   password is generated, stored and applied to the admin account without rebuilding the database
   and without a person seeing it.

---

### User Story 6 - The owner is warned before the fixed storage fills (Priority: P2)

The free database's storage is fixed at 50 GB and cannot grow. An alarm warns the owner by email
when it is 70% full (35 GB), early enough to clean up or decide to move to a paid size.

**Why this priority**: A full database stops every app, but filling 35 GB takes time; the alarm
must exist from day one (constitution X), yet it matters later than the database itself.

**Independent Test**: After the apply, list prod's alarms and confirm one storage alarm for the
database at 70%, with a severity, sending to `prod-alerts`, naming its runbook entry. Tests on the
planned configuration assert the threshold and the destination.

**Acceptance Scenarios**:

1. **Given** the database exists, **When** prod's alarms are listed, **Then** one storage alarm
   watches it with a 70% threshold, severity "warning", and the `prod-alerts` topic.
2. **Given** storage use passes 70%, **When** the alarm fires, **Then** the owner gets an email and
   the runbook entry says what to do (find what grew, clean up, or record a decision to move to a
   paid size).

---

### User Story 7 - Tests prove the guards without touching the cloud (Priority: P1)

Automated tests on every pull request prove that deletion protection is on, that the database has
no public address and only the `mysql` security group, that no version is set and version and
configuration changes are ignored, that the password is generated and never an output, that the
alarm is at 70%, and that the required tags are present.

**Why this priority**: The database's settings will be revisited for years; tests are what stop a
careless edit from removing protection or exposing it.

**Independent Test**: Run the repository's test command; it passes. On a scratch branch, turn off
deletion protection, add a public address or an address-range rule, set a version, or remove a tag;
confirm each makes a test fail.

**Acceptance Scenarios**:

1. **Given** the prod stack and its database module, **When** the tests run, **Then** they assert
   each guard above, with mocked providers and plans only.
2. **Given** any of those guards is removed, **When** the tests run, **Then** at least one fails
   naming the guard.

---

### Edge Cases

- **A free MySQL system already exists** in the tenancy (only one is allowed): the apply fails at
  creation. The owner either adopts it with an `import` block (constitution I) or deletes it first;
  terra never creates a second, paid one silently.
- **Free MySQL is not offered in the region** (it exists only in the home region): the plan or
  apply fails, nothing paid is created; the region is fixed and recorded.
- **Oracle upgrades the database outside the chosen window** (an urgent security fix): accepted;
  terra still shows no change, and the event is visible in the provider's work requests.
- **Storage reaches 100%**: the free system cannot grow; writes fail. The 70% alarm is the guard; the
  runbook's paths are clean-up, or a recorded decision (ADR) to move to a paid shape (constitution
  II, XI) in its own brief.
- **The database's address changes** (only if it is ever rebuilt): pons's endpoint changes; the
  rebuild itself is blocked by protection and the `allow-destroy` guard, and the output change
  needs a linked pons change.
- **Inactive free resources**: if Oracle reclaims or stops idle free databases, the alarm and the
  runbook cover it; real use by pons is the mitigation, never synthetic load (constitution II).
- **Password rotation while apps are connected**: the admin account is used only by pons, so
  rotating it does not affect application users created by pons.
- **The prod vault secret is deleted by hand**: this is drift, and an incident (constitution I).
  OCI does not delete a secret at once: it schedules the deletion and keeps the name reserved, so
  Terraform cannot simply recreate it. The owner cancels the scheduled deletion, and the next plan
  is empty again. The password itself is unchanged, because it is held in state.
- **A new server joins prod later**: it reaches the database only if the servers list puts it in
  `db-client`; nothing in this brief needs to change.

## Requirements *(mandatory)*

### Functional Requirements

**The database**

- **FR-001**: The prod stack MUST create exactly one managed MySQL database system on the free shape,
  standalone, with the fixed 50 GB storage, through a database module (constitution V); the module
  MUST take the environment name as an input and MUST NOT configure providers.
- **FR-002**: The database MUST sit in prod's data subnet, MUST have no public address, and MUST be
  attached to the `mysql` security group only.
- **FR-003**: The database's address MUST stay the same across applies and provider upgrades, and
  MUST be given to pons as an output (address and port), together with the admin secret's id.
- **FR-004**: terra MUST create only the admin account. It MUST NOT create databases, users,
  grants or configuration inside MySQL (constitution VIII). An automated check MUST fail if
  terra's code contains any MySQL database, user or grant resource, or a MySQL provider.
- **FR-005**: Analytics, lakehouse and other provider-only features of the service MUST NOT be
  enabled (constitution IX).

**Protection and upgrades**

- **FR-006**: Deletion protection MUST be on at the provider, and a final backup MUST be kept if the
  database is ever deleted.
- **FR-007**: The code MUST NOT set a MySQL version, and MUST ignore the version and configuration
  the provider reports, so the provider's upgrades never show as a change or cause a rebuild.
- **FR-008**: Upgrades MUST be scheduled in a weekly maintenance window whose start day and time is
  one input of the prod stack, defaulting to Sunday 05:00 UTC: 06:00 Sunday in Nigeria (no daylight
  saving), and Saturday night in the US (00:00–01:00 Eastern, 21:00–22:00 Pacific, depending on
  daylight saving). The slot is fixed in UTC, so US local times move by an hour with daylight
  saving.
- **FR-009**: A plan that deletes or replaces the database MUST be blocked by the existing
  `allow-destroy` guard; this brief MUST NOT weaken that guard.
- **FR-010**: Automatic backups MUST stay on with the free system's retention; longer retention is
  pons's nightly dump to R2, not this brief.

**Network access**

- **FR-011**: The database MUST accept connections on the MySQL port only from members of the
  `db-client` security group (today `app` and `workers`), using the rule spec 003 already created; no
  rule MAY admit an address range.
- **FR-012**: No path from uat's or dev's network to prod's network MAY be added (no peering, no
  gateway, no route), and none from the internet (constitution III, IV).

**Admin password**

- **FR-013**: The admin password MUST be generated by terra, MUST meet the provider's password
  rules, and MUST be stored only in the prod vault secret `pons-mysql-admin` and in the database.
  No person types, copies or reads it, and it MUST NOT be an input, a tfvars value or a GitHub
  secret.
- **FR-014**: The password MUST NOT appear in plans, pull-request comments, outputs or CI logs; it
  is held in state, which is private (constitution VII).
- **FR-015**: pons's identity MUST gain read access to `pons-mysql-admin` by name, through the
  existing list of prod secrets pons may read. No person, server, or uat or dev identity MAY read
  it. terra's own CI credentials, which write the secret and hold the state that already contains
  it, are not counted as readers.
- **FR-016**: The password MUST be rotatable without rebuilding the database and without a person
  seeing it; the rotation steps MUST be in `docs/runbook.md`. terra's half of a rotation (a new
  secret version) ships in this brief. The half inside MySQL (changing the admin password to the
  new version) is pons's rotation playbook, a linked pons change. Until that playbook exists, the
  runbook says rotation is unavailable.

**Alerting (same change)**

- **FR-017**: The database MUST have one storage alarm that fires at 70% of its 50 GB, severity
  "warning", sending to the `prod-alerts` topic.
- **FR-018**: The alarm MUST name its entry in `docs/runbook.md`, and the runbook MUST gain the
  entries for the storage alarm, password rotation and maintenance.

**Tags, tests and proofs**

- **FR-019**: The database, the secret and the alarm MUST carry `env = "prod"`, `role = "mysql"`
  where applicable, `stack = "prod"` and `managed_by = "terra"`.
- **FR-020**: Plan-only tests with mocked providers MUST assert: deletion protection on; final
  backup kept; no public address; `mysql` security group only; no version set; version and
  configuration ignored; maintenance window from the input; password generated and not an output;
  alarm at 70% to `prod-alerts`; required tags.
- **FR-021**: After the apply, proofs recorded in `docs/proofs/` MUST show: deletion protection on
  (read back); a successful connection with a MySQL greeting from `app` and from `workers`; a failed
  connection from a uat server; no public address and no route from outside prod's network. None
  of the proofs MAY require a person to handle the password.
- **FR-022**: The build guide MUST be updated where this brief differs from it: the admin password
  is generated and kept in the prod vault, not in a password manager or a GitHub secret.

### Key Entities

- **Main database**: the managed MySQL system in prod; attributes: shape (free), storage (50 GB,
  fixed), subnet (data), security group (`mysql`), address and port, deletion protection, final
  backup, maintenance window, tags.
- **Admin secret** (`pons-mysql-admin`): the generated admin password in the prod vault; read only by
  pons; its id is an output, its value never is.
- **Storage alarm**: watches the database's storage use; threshold 70%, severity warning,
  destination `prod-alerts`, runbook entry.
- **Database clients**: the `db-client` security group and its members (`app`, `workers`), from
  specs 003 and 004.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the apply, the prod plan shows 0 changes, and the weekly drift check stays empty
  through at least one provider upgrade of the database.
- **SC-002**: From each of the 2 prod servers, a connection to the database succeeds on the first
  try; from a uat server and from outside the cloud, 100% of attempts fail.
- **SC-003**: Deletion protection reads back as on, and 0 plans that would delete or replace the
  database pass the pull-request checks without the `allow-destroy` label.
- **SC-004**: The admin password is seen by 0 people: it appears in 0 plans, pull-request comments,
  outputs or log lines.
- **SC-005**: pons can read the admin secret, and 0 people, servers, or uat or dev identities can
  (terra's own CI credentials excepted, per FR-015).
- **SC-006**: The owner is emailed within one alarm interval of storage passing 70% (35 GB).
- **SC-007**: The monthly bill for this brief is 0 USD on the next invoice.
- **SC-008**: Each guard in FR-020, when removed on a scratch branch, makes at least one test fail.

## Assumptions

- The free managed MySQL system is still unused in the tenancy and offered in the home region (the
  region prod already runs in). If one exists, it is adopted, not duplicated.
- The everyday prod credential already manages managed MySQL, vault secrets and alarms in prod
  (spec 001), so bootstrap changes only by one name in pons's secret list; that bootstrap apply is an
  owner step, like the others.
- The free system's storage includes its automatic backups at no charge; backup retention is the
  free system's (about 1 day); pons's nightly dump to R2 is the real backup.
- The admin account has a fixed, non-default name chosen in the plan; only the password is secret.
- A connection check uses the MySQL greeting that the server sends before any login, so proving
  connectivity needs no password.
- The dev network does not exist yet; its isolation is proved structurally now (no peering, gateway
  or route) and by a live connection test in the dev brief.
- The provider's storage metric for the database is available to OCI alarms; the exact metric is
  settled in the plan.
- Prod's existing `allow-destroy` guard and the owner's approval on apply (with its recorded
  exception) are the deletion guards in CI; `prevent_destroy` cannot take a variable.
- The build guide's mention of a GitHub secret for the admin password is superseded by this brief.
