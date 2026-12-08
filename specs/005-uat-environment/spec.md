# Feature Specification: Throwaway uat environment for testing server-level changes

**Feature Branch**: `005-uat-environment`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Provide a throwaway uat environment that the owner can create or
destroy with a button, from any branch, to test infrastructure changes on a real server before they
reach production. It is built from exactly the same network and server building blocks as prod, in
its own separate network, and it can never reach prod. It uses its own credential, confined to the
uat compartment, and keeps its state in its own store that cannot be used to read prod. Pressing the
button is the approval, so no extra click is needed. The server joins its own tunnel, is reachable
over SSH only through Cloudflare Access, and has the same alarms as prod, sent to a separate
low-priority channel. Only one uat exists at a time. An hourly job destroys any uat older than 3
hours, so a forgotten test never keeps costing money. On creation, the run lists what the
configuration tool needs to reach the server. Once this exists, every server-level change must be
tested here before merge. Each 3-hour run costs about $0.06."

## Clarifications

### Session 2026-12-08

- Q: The region allows one NAT gateway and prod holds it; how does the uat server reach the
  internet? → A: Ask Oracle to raise the tenancy's NAT gateway limit to 3 (uat now, dev later);
  each uat run builds its own NAT gateway with the prod network module. NAT gateways are free. uat
  cannot be applied until Oracle approves (FR-008).
- Q: Cloudflare cannot confine a credential to uat's own objects; how is the uat Cloudflare side
  arranged? → A: The uat tunnel, `ssh-uat` and its Access application are permanent and live in
  merged code applied by an approved pipeline from `main`; the tunnel token sits in the uat vault.
  uat runs receive no Cloudflare credential at all. Accepted trade-off: the Cloudflare side of the
  tunnel module is not exercised by uat runs (FR-011).

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | New `uat` stack (OCI only: network, server, alarms). `global` gains the permanent uat pieces (`stacks/global/uat.tf`): the uat tunnel, `ssh-uat` and its Access application, the `uat-ci` service token and the `uat-alerts` topic, and writes both uat tokens to the uat vault (plan research R1). `bootstrap` gives the everyday credentials the rights global needs in `ai/uat`, narrows the `terraform-uat` credential to what a run uses, and lets pons read the uat `pons-access-ci` (research R2, R3). The pipeline gains a uat create/destroy workflow and an hourly reaper, and the checks gain the "tested on uat" status. `prod` and `dev` are not changed. The constitution's exception "VI: uat test for server-level changes" ends with this feature. Outside the repo: an Oracle service request raising the NAT gateway limit to 3. |
| Resources added | Per uat run (created by the button, destroyed by the button or the reaper): 1 network (10.20.0.0/16, one private subnet 10.20.1.0/24) with its own NAT and service gateways, built by the prod network module; 1 server `uat-uat` (1 core, 6 GB, 50 GB) built by the prod server module; server alarms (down, CPU, memory) on a `uat-alerts` low-priority channel. Permanent (applied from `main`): 1 Cloudflare tunnel for uat with its route `ssh-uat` to SSH, the `ssh-uat` hostname, its Access application (owner's email, and a `uat-ci` service token for pons), the `uat-ci` Access service token, the vault secrets `server-uat-tunnel-token` and `pons-access-ci` in the uat vault, and the `uat-alerts` topic with the owner's subscription. Lasting: 2 workflows (create/destroy, reaper) and the uat alert channel's subscription if it must outlive runs. |
| Resources changed | None in prod. The constitution's Active Exceptions table loses the uat-test exception. |
| Monthly cost | Under 1 cent per 3-hour run on Oracle's published Always Free Arm allowance of 4 cores, 24 GB and 200 GB of disk. Compute is free: prod's 2 cores and 12 GB, the always-on dev server's 1 core and 6 GB (brief 10, not built yet) and uat's 1 core and 6 GB make exactly 4 cores and 24 GB. Disk is not: prod's 150 GB (`app` 50, `workers` 100) plus dev's 50 GB is 200 GB, so uat's 50 GB is all over the free amount; 50 GB for 3 hours at about 0.0425 USD per GB-month ≈ 0.009 USD. Until dev exists the total with uat is 200 GB and a run costs 0 USD. Worst case, about 0.07 USD per run, under the strict 2-core, 12 GB reading the constitution (II) applies until the larger allowance is confirmed on an invoice: 1 core × 0.01 USD + 6 GB × 0.0015 USD per hour × 3 h ≈ 0.057 USD, plus the disk. Network pieces (NAT gateways included), the permanent tunnel, Access, the vault secrets, the alert topic and alarms are free in both cases. **Expected monthly cost**: about 10 runs a month: under 0.10 USD on the 4-core, 24 GB allowance, about 0.66 USD on the strict reading; on the strict reading about 15 runs pass the tenancy's 1 USD budget alert. |
| uat test required | This feature *is* the uat. Its own first runs are the test: create, configure with pons, destroy, and a reaped forgotten run (FR-017). |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The owner creates a uat server from any branch with one button (Priority: P1)

Before merging a change to the network, firewall, image, boot step or server module, the owner
presses "create" on the uat workflow and picks the pull request's branch. The run builds a separate
uat network and one server from that branch's code, with the same building blocks prod uses, and
ends by listing what pons needs to reach it. No approval step follows the button: pressing it is the
approval.

**Why this priority**: Without it, server-level changes reach prod untested; this is the whole
point of the feature.

**Independent Test**: Press create on a branch; the run finishes without any further click, a uat
server exists in the uat compartment with its own network, and the run's summary lists the server's
SSH hostname, private address, inventory tags and the secret ids pons reads.

**Acceptance Scenarios**:

1. **Given** no uat exists, **When** the owner presses create on any branch, **Then** the run
   builds the uat network and server from that branch's code with no further approval.
2. **Given** a created uat, **When** its network and server are compared with prod's, **Then** they
   come from the same network and server modules, with only uat's inputs (address range, size,
   names) differing.
3. **Given** the create run finishes, **When** the owner reads its summary, **Then** it lists the
   SSH hostname, the server's private address, its tags (`env = uat`, `role`, `stack`,
   `managed_by`), and the ids (never values) of any secret pons needs.
4. **Given** the cloud has no Arm capacity, **When** the server is created, **Then** the run
   retries as the prod apply does (spec 004), and fails plainly if retries run out.

---

### User Story 2 - uat can never touch or reach prod (Priority: P1)

uat has its own network with no connection to prod's, its own credential that can change only the
uat compartment, and its own state store. Code from an unmerged branch runs with that credential,
so even a wrong or hostile branch cannot change, read or connect to anything in prod.

**Why this priority**: The button runs unreviewed branch code; environment isolation is a core rule
(constitution IV, VI).

**Independent Test**: Read the uat credential's rules and confirm they name only the uat
compartment and the uat state store. With that credential, try to list prod resources and read the
prod state; both are refused. From the uat server, try to connect to the prod servers and the prod
database address; no path exists. Confirm the uat run cannot obtain any prod credential.

**Acceptance Scenarios**:

1. **Given** the uat credential, **When** it tries to read or change anything in prod, global or
   dev, or read their state, **Then** it is refused.
2. **Given** the uat server, **When** it tries to reach any prod address, **Then** it fails: the
   networks are separate and not peered.
3. **Given** a branch that edits the uat workflow to ask for prod write credentials, **When** it
   runs, **Then** it receives none: write credentials are released only to runs from `main`. (The
   read-only plan credentials are reachable from any same-repository branch, as since spec 001;
   uat adds no new reach.)
4. **Given** the uat server's identity, **When** it reads a prod secret, **Then** it is refused; it
   reads only the uat vault.

---

### User Story 3 - The owner and pons reach the uat server only through Access (Priority: P1)

The uat server has no public address. It joins its own tunnel, reading its token from the uat vault
at first boot exactly as prod servers do. The tunnel, `ssh-uat` and its Access application are
permanent and come from merged code; while no uat server runs, the tunnel is simply inactive. SSH reaches it only through `ssh-uat` behind Cloudflare
Access, for the owner by email login and for pons by a service token.

**Why this priority**: pons must run its playbook against uat, or the test proves nothing about the
server-level change.

**Independent Test**: After create, SSH to `ssh-uat` from the owner's laptop after an email login,
and from a CI job with the service token; both reach the server. Without a login or token, Access
refuses. Read the server's boot data; it holds no token.

**Acceptance Scenarios**:

1. **Given** a created uat, **When** the owner SSHes to `ssh-uat` after logging in, **Then** the
   session reaches the server through its tunnel.
2. **Given** pons with its service token, **When** it connects to `ssh-uat`, **Then** it reaches the
   server without a person logging in, and runs its playbook.
3. **Given** a request without a login or token, **When** it reaches `ssh-uat`, **Then** Access
   refuses it.
4. **Given** the server, **When** its network attachment and boot data are read, **Then** it has no
   public address, the legacy metadata endpoint is off, and no credential is in boot data.

---

### User Story 4 - Nothing is left running: destroy button and 3-hour reaper (Priority: P1)

When the test is done the owner presses destroy and everything the run created is removed. If the
owner forgets, an hourly job destroys any uat older than 3 hours. A forgotten test never keeps
costing money.

**Why this priority**: uat is the only thing in the repo that costs money by the hour.

**Independent Test**: Create a uat, press destroy, and confirm the uat compartment holds no server,
network, tunnel or hostname from the run and the uat state is empty. Create another, leave it, and
confirm the reaper removes it in its first run after it turns 3 hours old.

**Acceptance Scenarios**:

1. **Given** a uat exists, **When** the owner presses destroy, **Then** every resource the run made
   is removed and the uat state is empty; the permanent tunnel, hostname, Access application and
   token secret stay, and the tunnel shows inactive.
2. **Given** a uat older than 3 hours, **When** the hourly reaper runs, **Then** it destroys it.
3. **Given** a uat younger than 3 hours, or no uat, **When** the reaper runs, **Then** it does
   nothing and succeeds.
4. **Given** a uat created from a branch that has since changed or been deleted, **When** destroy or
   the reaper runs, **Then** everything in the uat state is still destroyed.
5. **Given** a destroy fails part-way, **When** the run ends, **Then** it fails visibly, alerts the
   owner, and the next reaper run tries again.

---

### User Story 5 - Only one uat at a time (Priority: P2)

There is a single uat. Pressing create while one exists does not build a second or silently
rebuild the first from another branch; it stops and says a uat already exists, from which branch,
and when it will be reaped.

**Why this priority**: Two overlapping tests would share state and cost double; mixing two branches'
code in one uat would make results meaningless.

**Independent Test**: With a uat running, press create on another branch; the run refuses with the
existing uat's branch and age. Press create and destroy at the same moment; one waits for the other.

**Acceptance Scenarios**:

1. **Given** a uat exists, **When** create is pressed again (same or another branch), **Then** the
   run stops without changing anything and names the existing uat's branch and creation time.
2. **Given** two uat runs start at once (create, destroy or reaper), **When** they run, **Then** they
   run one after the other, never together.

---

### User Story 6 - uat has the same alarms as prod, on a low-priority channel (Priority: P2)

The uat server gets the same down, CPU and memory alarms a prod server gets, because they come from
the same server module. Their notifications go to a separate low-priority channel, so a uat alarm
is never mistaken for a prod incident.

**Why this priority**: A server-level change that breaks alarms must be caught on uat; but uat
alarms must not wake anyone.

**Independent Test**: After create, list the uat alarms and confirm down, CPU and memory exist with
severity and runbook entries, sending to `uat-alerts`, not `prod-alerts`.

**Acceptance Scenarios**:

1. **Given** a created uat, **When** its alarms are listed, **Then** it has the same three alarms as
   a prod server, each with a severity and runbook entry.
2. **Given** a uat alarm fires, **When** it is delivered, **Then** it arrives on the uat low-priority
   channel and its subject marks it as uat.
3. **Given** a normal destroy, **When** the server goes away, **Then** no alarm fires.

---

### User Story 7 - Server-level changes cannot merge untested (Priority: P1)

Once uat exists, every pull request that changes the network, firewall, image, boot step or server
module must show a successful uat run from its branch before merge. The constitution exception that
waived this ends.

**Why this priority**: The rule only protects prod if it is applied every time.

**Independent Test**: Open a pull request that touches the server module with no uat run; its checks
show the uat test as missing. Run uat create (and pons) on the branch's latest commit; the check
turns green.

**Acceptance Scenarios**:

1. **Given** a pull request touching a server-level path, **When** its checks run, **Then** they
   report whether a successful uat create exists for the branch's latest commit, and fail if not.
2. **Given** a pull request touching no server-level path, **When** its checks run, **Then** no uat
   test is required.
3. **Given** this feature merges, **When** the constitution is read, **Then** the exception "VI: uat
   test for server-level changes" is gone and the runbook describes the uat test procedure.

---

### User Story 8 - Tests prove isolation and the reaper without touching the cloud (Priority: P1)

Automated tests on every pull request prove that the uat stack uses the prod network and server
modules, uses the uat address range and compartment, has no path to prod, gives the server no public
address, tags everything for the reaper, sends alarms to the uat channel, and that the reaper's age
rule destroys at more than 3 hours and not before.

**Why this priority**: The isolation must hold on every branch that will ever run in uat.

**Independent Test**: Run the repository's test command; it passes. On a scratch branch, point uat
at the prod range or compartment, add a peering, or set the reaper limit to 30 hours; a test fails.

**Acceptance Scenarios**:

1. **Given** the uat stack, **When** the tests run, **Then** they assert the guards listed above.
2. **Given** a created-at time 2 h 59 min or 3 h 01 min old, **When** the reaper's age rule is
   tested, **Then** it keeps the first and destroys the second.

---

### Edge Cases

- **The branch's code fails to create everything**: the run fails visibly; whatever was created is
  in uat state and is destroyed by the destroy button or the reaper.
- **The branch changes the uat stack itself**: allowed; the uat credential still confines it to uat.
- **The branch removes the creation-time tag**: the reaper must still destroy a uat whose age it
  cannot read (treated as expired), so a branch cannot exempt itself.
- **The reaper fails or GitHub's schedule is delayed**: scheduled jobs can run late; the bound is
  "about 3 hours, plus the schedule's delay". A failed reaper run alerts the owner; the tenancy
  budget alert is the backstop.
- **The repository has no activity for 60 days**: GitHub disables scheduled workflows; the runbook
  notes this, and a uat cannot be created without activity anyway.
- **No Arm capacity**: retried as in prod (US1); if it still fails, the owner retries later.
- **Free allowance**: on the published 4-core, 24 GB allowance, uat's compute is free once dev exists
  only because prod, dev and uat together use exactly 4 cores and 24 GB; any later growth of prod or
  dev makes uat's compute billed. Disk goes over 200 GB (250 GB) while uat runs, under 1 cent a run.
  On the strict reading uat costs about 0.07 USD a run. The invoice after the first runs settles which reading holds. Prod's
  plan guard counts only prod servers and is unchanged.
- **The uat tunnel disconnects on destroy**: expected; the uat tunnel has no disconnect alert, so
  nothing pages the owner (US6, FR-013).
- **Oracle has not yet raised the NAT gateway limit**: the uat network cannot be created; the create
  run fails at the NAT gateway with the limit error, and the runbook points to the service request.
  uat stays unusable, and the constitution exception stays, until the limit is raised.
- **A second uat server reuses the same tunnel token**: only one uat exists at a time (FR-002), so one
  token serves every run; each new server reads it at first boot.
- **The uat tunnel token leaks**: it opens only `ssh-uat`, still behind Access; it is rotated by the
  same runbook step as prod tokens.
- **A branch changes the tunnel or Access module**: its Cloudflare effect is seen only in the prod
  plan on its pull request, not on uat (accepted trade-off, Clarifications).
- **pons runs against uat while destroy starts**: destroy wins; the pons run fails, which is
  expected.

## Requirements *(mandatory)*

### Functional Requirements

**Workflows**

- **FR-001**: A uat workflow MUST create or destroy the uat environment from any branch the owner
  chooses, started by hand. Starting it MUST be the only approval: no further click.
- **FR-002**: Only one uat MAY exist: create MUST refuse, without changes, when the uat state holds
  resources, naming the existing uat's branch and creation time; all uat runs (create, destroy,
  reaper) MUST be serialised.
- **FR-003**: An hourly reaper MUST destroy the uat when it is more than 3 hours old, judged from a
  creation time recorded when the uat is made; a uat whose creation time cannot be read MUST be
  treated as expired. Destroy and the reaper MUST remove everything in the uat state whatever branch
  created it.
- **FR-004**: On create, the run MUST list in its summary what pons needs: the SSH hostname, the
  server's private address, its tags, and the ids (never values) of the secrets pons reads for uat.
- **FR-005**: A create, destroy or reaper failure MUST fail the run visibly and notify the owner.

**Isolation**

- **FR-006**: uat runs MUST use the `terraform-uat` credential only: confined to the uat compartment
  and the `terraform-state-uat` store. No uat run MAY receive any other credential. Write
  credentials for prod, global, dev and bootstrap MUST be released only to runs from `main`; the
  read-only plan credentials stay reachable from same-repository branches (spec 001 research R7).
- **FR-007**: The uat stack MUST NOT read any other stack's state; values it needs from elsewhere
  (zone, account, compartment ids) MUST be inputs.
- **FR-008**: uat MUST have its own network (10.20.0.0/16, private subnet 10.20.1.0/24) built by the
  prod network module unchanged, with no peering or route to prod or dev, no internet gateway and no
  public address. It MUST get its own NAT gateway and service gateway from that module, so the
  server's outbound traffic leaves through uat's NAT gateway and never through prod. This needs the
  tenancy's NAT gateway limit raised to 3 (uat now, dev later) by an Oracle service request, which is
  a prerequisite of the first uat apply and is recorded in the runbook.
- **FR-009**: The uat server MUST be built by the prod server module unchanged: Arm shape, Ubuntu
  24.04 for Arm, 1 core, 6 GB, 50 GB (the server module's minimum disk), no public address, legacy metadata off, tags `env = uat`,
  `role`, `stack = uat`, `managed_by = "terra"`, display name `uat-<role>`.
- **FR-010**: The uat server MUST read its tunnel token from the uat vault with its own identity at
  first boot; it MUST NOT be able to read any other environment's vault.

**Access and tunnel**

- **FR-011**: The uat tunnel, its route from `ssh-uat` to the server's SSH port, the `ssh-uat`
  hostname and its Access application (owner's email for people, a `uat-ci` service token for pons)
  MUST be
  permanent, defined in merged code with the same tunnel and Access modules prod uses, and applied
  only from `main` with the owner's approval. Its token MUST be stored as `server-uat-tunnel-token`
  in the uat vault. uat runs MUST NOT receive any Cloudflare credential, and the uat stack MUST NOT
  create or change any Cloudflare object.
- **FR-012**: Access MUST refuse any request to `ssh-uat` without a login or token.

**Alerting**

- **FR-013**: The uat server MUST get the same server alarms as prod (down, CPU, memory, from the
  server module), each with severity and runbook entry, sent to a separate `uat-alerts` low-priority
  channel that is not `prod-alerts`. A normal destroy MUST NOT fire any alarm. The permanent uat
  tunnel MUST NOT have an active disconnect alert, because it is disconnected whenever no uat runs.

**Policy and enforcement**

- **FR-014**: The checks on every pull request MUST detect changes to server-level paths (network,
  firewall, image, boot step, server module) and fail unless a successful uat create exists for
  the branch's latest commit. The pons run on that uat is attested by the owner in the pull request
  (terra cannot see pons's runs).
- **FR-015**: The constitution's exception "VI: uat test for server-level changes" MUST be removed
  in this feature's pull request, and the runbook MUST describe the uat test procedure, the reaper
  and its failure.

**Tests, checks and proofs**

- **FR-016**: Automated tests (plan only, no cloud access) MUST assert: the uat stack uses the prod
  network and server modules; the uat range, compartment and vault; no peering, internet gateway or
  public address; uat's own NAT gateway; no Cloudflare provider or resource in the uat stack;
  required tags and the creation time; alarms on the uat channel; the permanent uat tunnel's route,
  Access policies and token secret in the uat vault; and the reaper's age rule at the 3-hour
  boundary, including a missing creation time.
- **FR-017**: After the first real runs, the following MUST be checked and recorded in
  `docs/proofs/`: create from a non-`main` branch with no approval click; the summary lists what
  pons needs; SSH through Access for the owner and for pons's token, and refused without; pons runs
  its playbook on uat; the uat credential is refused on prod resources and prod state; the uat
  server cannot reach prod servers or the prod database address, and cannot read a prod tunnel
  token (closing spec 004's deferred proof); a second create is refused; destroy leaves the uat
  compartment and state empty; a forgotten uat is reaped after 3 hours; the month's invoice shows
  whether uat runs cost under 1 cent (4-core, 24 GB allowance) or about 0.07 USD each.
- **FR-018**: The pull request MUST state the cost: under 1 cent per 3-hour run within the 4-core, 24 GB
  allowance (50 GB of disk over the free 200 GB once dev exists), at most about 0.07 USD on the strict reading.

### Key Entities

- **uat environment**: one throwaway network and server, living at most about 3 hours; the only
  state in the uat store.
- **Permanent uat tunnel**: the tunnel, `ssh-uat` hostname and Access application, applied from
  `main`; inactive between runs; its token in the uat vault.
- **uat credential**: confined to the uat compartment and uat state store; the only credential a
  uat run receives.
- **Creation time**: recorded when the uat is made; the reaper's measure of age.
- **uat workflow / reaper**: the create-destroy button and the hourly cleanup.
- **uat alert channel**: low-priority destination for uat alarms, separate from `prod-alerts`.
- **Handover summary**: what pons needs to reach the uat server, listed by the create run.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The owner goes from pressing create to an SSH session on the uat server in under
  15 minutes (Arm capacity permitting), with 0 approval clicks after the button.
- **SC-002**: 0 successful attempts by a uat run or the uat server to read, change or connect to
  anything in prod.
- **SC-003**: 0 uat environments older than 3 hours plus one reaper interval exist at any time,
  allowing for GitHub's delay in starting scheduled runs; a missed reaper run is caught by the next.
- **SC-004**: After destroy, 0 uat resources remain and the uat state is empty.
- **SC-005**: At most 1 uat exists at any moment.
- **SC-006**: 100% of pull requests touching server-level paths show a uat test result before merge.
- **SC-007**: Each 3-hour run costs under 1 cent within the 4-core, 24 GB allowance (disk only), and at most about 0.07 USD on the strict reading; nothing uat-related is billed between runs.
- **SC-008**: 0 uat alarms reach the prod alert channel.

## Assumptions

- From spec 001, already in place: the uat compartment, the uat vault, the uat server identity that
  reads only the uat vault, the `terraform-uat` credential (manages only `ai:uat`, reads and writes
  only `terraform-state-uat`), and the `uat` GitHub environment holding it.
- Every prod, global, dev and bootstrap **write** credential is held in a GitHub environment that
  accepts only `main`; the read-only plan credentials (`everyday-plan`, `identity-plan`) accept any
  same-repository branch (spec 001 research R7); no repository-level secret grants anything. This is
  checked during the proofs (US2 scenario 3).
- The network and server modules (specs 003, 004) are reused unchanged; if uat needs something they
  lack (for example a single subnet), it becomes a module input that prod's behaviour does not
  change, tested by prod's existing tests.
- uat runs one server, role `uat`, sized 1 core, 6 GB, 50 GB. Configuration is pons's job: the
  button only builds the server and lists the handover; starting pons's test workflow is pons's
  concern.
- The uat server is not watched by the outside uptime monitors or by Prometheus (build guide).
- uat has no sites and no database; it never gets a path to the prod database (constitution IV).
- The low-priority channel is an email subscription to the owner's address with a uat-marked
  subject; it may be filtered by the owner's mail rules.
- Scheduled GitHub jobs can start late; the 3-hour limit is enforced at the first reaper run after
  the limit.
- Oracle approves the NAT gateway limit increase at no cost; NAT gateways carry no charge in OCI.
  The 2026-12-07 decision to live with one NAT gateway is superseded.
- pons reaches `ssh-uat` with its own Access service token `uat-ci`, made with the uat tunnel and
  stored in the uat vault as `pons-access-ci`; pons is granted read access to that one uat secret
  (plan research R1, R3). prod's `prod-ci` token does not open `ssh-uat`.
- The build guide's "UAT has no Tunnel" line is stale (CLAUDE.md); every server, uat included, gets
  its own tunnel (constitution III).
- Out of scope: dev (brief 10), MySQL (brief 6), pons's playbooks and its infra-test workflow.
