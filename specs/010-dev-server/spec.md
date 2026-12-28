# Feature Specification: Stopped-by-default dev server for coding tools and agents

**Feature Branch**: `010-dev-server`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Provide a development server for the owner's coding tools and agents,
in its own network with no path to the production database, the AI database or any prod server, and
reachable only through Cloudflare Access for SSH and the coding web interface. It is built from the
same building blocks as prod and changed only through CI with approval. Because it costs money while
running until a larger free allowance is confirmed, it stays stopped by default. The owner starts
and stops it with buttons, using a credential that can only start and stop it, and it is stopped
automatically every night at a chosen time. Its running state is never reported as drift, and its
alarms go to a low-priority channel without reporting a deliberate stop as an outage. Checks after
apply prove it cannot reach any prod resource. It costs about $0.02 per running hour until a larger
free allowance is confirmed. The 1 USD budget alert is expected to fire in months when dev is used."

## Clarifications

### Session 2026-12-11

- Q: Which coding web interfaces does dev serve? → A: two, both owner-only behind Access:
  `code.appliedintelligent.com` (T3 Code, local port 3773) and `vscode.appliedintelligent.com`
  (VS Code in the browser, code-server, local port 8080). Wherever this spec says "the coding web
  interface" or `code.appliedintelligent.com`, the same rules (owner only, never a CI token, not a
  public site, no outside monitor) apply to `vscode.appliedintelligent.com`. pons's side:
  `docs/pons/dev-role.md`.

### Session 2026-12-28

- Q: Should dev keep stopping every night at 22:00 UTC? → A: No. The owner runs dev non-stop:
  prod (2 cores, 12 GB), dev (1, 6) and a uat run (1, 6) fit the 4-core, 24 GB allowance exactly,
  so dev running costs 0 USD. FR-010 and User Story 3 are withdrawn and the schedule removed. Given
  up: the guard against billing if the allowance or the sizes change; the stop button stays. A dev
  stopped by hand keeps its down alarm quiet for 89 days, and nothing renews that by itself.

### Session 2026-12-10

- Q: At what time is dev stopped every night? → A: 22:00 UTC (FR-010).
- Q: The description prices dev at about 0.02 USD per running hour, but the owner ruled on
  2026-12-08 that the free Arm allowance is 4 cores and 24 GB; which cost applies? → A: 0 USD under
  the 4-core, 24 GB ruling. Prod (2 cores, 12 GB), dev (1, 6) and a uat run (1, 6) together use
  exactly that. The description's 0.02 USD per hour and the "1 USD budget alert will fire" note are
  superseded. Stopped-by-default and the nightly stop stay: they guard against billing if the
  allowance or the sizes change, and keep the allowance's headroom for uat.
- Q: The plan's quiet-stop design needs `dev-operator` to suppress dev's down alarm; is that wider
  right acceptable? → A: yes (analysis I1).

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | New `dev` stack (OCI network, server, alarms, low-priority alert channel; Cloudflare tunnel, hostnames and Access for dev). Applied only from `main` in CI with the everyday credential, like prod. `bootstrap` to let pons read dev's CI Access token from the dev vault and to let `dev-operator` read and suppress dev alarms, and if the everyday credential lacks a right dev needs. The pipeline gains a start/stop workflow (buttons plus a nightly stop) using the existing `dev-operator` credential (spec 001 FR-014), and the plan/apply/drift workflows learn the `dev` stack. `global`, `prod` and `uat` are not changed, except global's check for DNS records not in code accepting the hostnames dev owns. |
| Resources added | 1 network (10.30.0.0/16, private subnet 10.30.1.0/24) with its own NAT and service gateways, built by the prod network module; 1 server `dev-dev` (1 core, 6 GB, 50 GB) built by the prod server module; 1 Cloudflare tunnel with routes for `ssh-dev` (SSH) and `code.appliedintelligent.com` (the coding web interface); Access applications for both hostnames (owner's email; a `dev-ci` service token on `ssh-dev` only, for pons); the tunnel token `server-dev-tunnel-token` and `pons-access-ci` in the dev vault; server alarms (down, CPU, memory) on a `dev-alerts` low-priority channel; 1 start/stop workflow with a nightly schedule. |
| Resources changed | None in prod or uat. |
| Monthly cost | **0 USD.** dev runs inside Oracle's Always Free Arm allowance of 4 cores, 24 GB and 200 GB of disk: prod uses 2 cores and 12 GB, dev 1 core and 6 GB, a uat run 1 core and 6 GB. Disk: prod's 150 GB plus dev's 50 GB is exactly the free 200 GB, kept while dev is stopped; each uat run then adds about 0.009 USD of disk (spec 005). Network, NAT gateway, tunnel, Access (under 50 users), vault secrets, alert channel and alarms are free. **Expected monthly cost**: 0 USD. |
| uat test required | No. dev reuses the network and server modules unchanged; a module change found necessary by this feature is a server-level change and needs its own uat run (constitution VI). |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The owner starts dev, codes through Access, and stops it (Priority: P1)

The owner presses "start" on the dev workflow, waits for the server to come up, then opens the coding
web interface at `code.appliedintelligent.com` or SSHes to `ssh-dev`, both after a Cloudflare login.
When done, the owner presses "stop". The buttons use a credential that can only start and stop the
dev server.

**Why this priority**: This is the feature: a coding server that runs only when wanted.

**Independent Test**: With dev stopped, press start; the run ends when the server is running. Log in
through Access and reach both hostnames. Press stop; the run ends when the server is stopped and
both hostnames no longer reach a server.

**Acceptance Scenarios**:

1. **Given** dev is stopped, **When** the owner presses start, **Then** the server starts and the
   run reports it running, with the two hostnames to open.
2. **Given** dev is running, **When** the owner presses stop, **Then** the server stops gracefully
   and the run reports it stopped.
3. **Given** dev is already in the requested state, **When** the button is pressed, **Then** the run
   changes nothing and succeeds, saying so.
4. **Given** dev is running, **When** the owner opens `code.appliedintelligent.com` or `ssh-dev`
   after an email login, **Then** the request reaches the server through its tunnel.
5. **Given** a request without a login (or, on `ssh-dev`, pons's token), **When** it reaches either
   hostname, **Then** Access refuses it.
6. **Given** no Arm capacity when starting, **When** start fails, **Then** the run fails plainly,
   naming the capacity error, and dev stays stopped.

---

### User Story 2 - dev can never reach prod (Priority: P1)

The dev server runs coding agents that execute code the owner did not write line by line. It has its
own network, not peered with prod or uat, and its identity reads only the dev vault. Checks after the
first apply prove it cannot reach the prod servers, the prod database, the AI database or any prod
secret.

**Why this priority**: Constitution IV; an agent mistake on dev must never touch production data.

**Independent Test**: From the dev server, try to connect to each prod server's private address, the
prod database address and any prod private address range; all fail. With the dev server's identity,
try to read a prod and a uat secret; both are refused. Record the results in `docs/proofs/`.

**Acceptance Scenarios**:

1. **Given** the dev server, **When** it connects to any prod address (servers, database, the range
   reserved for the AI database), **Then** the connection fails: the networks are separate and not
   peered, and dev has no internet gateway or public address.
2. **Given** the dev server's identity, **When** it reads a prod or uat secret, **Then** it is
   refused; it reads only the dev vault.
3. **Given** the dev stack, **When** its configuration is read, **Then** it reads no other stack's
   state except global's outputs, and nothing reads dev's.

---

### User Story 3 - dev is stopped every night (Priority: P1) — withdrawn 2026-12-28 (dev runs non-stop)

If the owner forgets to press stop, a scheduled run stops dev every night at a set time. A
forgotten session never runs all month.

**Why this priority**: dev is free only while the allowance and the server sizes stay as they are;
a server left running all month would turn into a bill the day either changes, and it holds the
allowance's headroom that uat needs.

**Independent Test**: Leave dev running past the nightly time; the next scheduled run stops it.
With dev already stopped, the scheduled run does nothing and succeeds.

**Acceptance Scenarios**:

1. **Given** dev is running, **When** the nightly time passes, **Then** the scheduled run stops it.
2. **Given** dev is stopped, **When** the nightly run fires, **Then** it changes nothing and
   succeeds.
3. **Given** the nightly stop fails, **When** the run ends, **Then** it fails visibly and notifies
   the owner.
4. **Given** the owner wants to keep working late, **When** the nightly stop has stopped dev,
   **Then** pressing start brings it back; there is no override that skips the nightly stop.

---

### User Story 4 - Running state is never drift; changes go only through CI with approval (Priority: P1)

The server's configuration (size, image, network, tags) changes only by pull request, plan and the
owner's approved apply from `main`, as prod does. Whether it is running or stopped is not
configuration: a plan or the weekly drift check never proposes to start or stop it, and an apply
never changes it.

**Why this priority**: A drift alarm every time the owner stops dev would make the drift check
noise; an apply that started dev would cost money silently.

**Independent Test**: Plan dev with the server stopped and again with it running; both plans are
empty. Run the drift check while dev runs; it reports no drift.

**Acceptance Scenarios**:

1. **Given** dev is stopped or running, **When** dev is planned, **Then** the plan shows no change to
   its state.
2. **Given** an approved apply that changes dev's configuration, **When** it runs, **Then** it
   leaves dev in whatever running state it found (a change that must recreate the server leaves the
   new one stopped).
3. **Given** the weekly drift check, **When** it runs, **Then** it plans dev too, and a non-empty
   dev plan is reported like prod's.
4. **Given** the first apply, **When** it creates the server, **Then** the server ends stopped.

---

### User Story 5 - The start/stop credential can do nothing else (Priority: P1)

The buttons and the nightly run use the existing `dev-operator` credential, which can only read and
power dev instances and silence dev's down alarm while dev is stopped on purpose. It cannot change dev's configuration, read any state, read any secret or touch
any other environment.

**Why this priority**: The buttons run often and the nightly one runs unattended; a leaked key must
open as little as possible (constitution VII).

**Independent Test**: With the `dev-operator` credential, start and stop dev (allowed); then try to
change the dev server's shape, delete it, read a secret, read state and list prod instances; all are
refused. Record the results in `docs/proofs/`.

**Acceptance Scenarios**:

1. **Given** the `dev-operator` credential, **When** it starts or stops a dev instance, **Then** it
   succeeds and sets or clears the down-alarm suppression.
2. **Given** the same credential, **When** it tries anything else (change, delete, read secrets or
   state, act outside dev), **Then** it is refused.
3. **Given** the start/stop workflow, **When** it runs, **Then** it receives no other credential.

---

### User Story 6 - Alarms are quiet when dev is stopped on purpose (Priority: P2)

The dev server gets the same down, CPU and memory alarms a prod server gets, from the same server
module, sent to a separate low-priority `dev-alerts` channel. A stop by the button or the nightly run
does not raise "down", and the dev tunnel has no disconnect alert, because it disconnects every time
dev stops.

**Why this priority**: dev alarms must catch a real fault while dev is in use, but a daily false
outage would teach the owner to ignore alerts.

**Independent Test**: List the dev alarms: down, CPU and memory exist, each with a severity and
runbook entry, sending to `dev-alerts`. Stop dev with the button; no alarm fires. While running, a
crash of the server raises "down" on `dev-alerts`.

**Acceptance Scenarios**:

1. **Given** the dev stack, **When** its alarms are listed, **Then** it has the three server alarms,
   each with a severity and runbook entry, on `dev-alerts`, not `prod-alerts` or `uat-alerts`.
2. **Given** dev is stopped by the button or the nightly run, **When** the alarms evaluate, **Then**
   none fires.
3. **Given** dev is running and the server stops responding without a requested stop, **When** the
   down alarm evaluates, **Then** it fires on `dev-alerts`, its subject marking it as dev.

---

### User Story 7 - pons configures dev through Access (Priority: P2)

pons installs the coding tools (its `dev` role). It finds the server by its tags and reaches
`ssh-dev` with its own `dev-ci` Access service token, read from the dev vault.

**Why this priority**: Without the tools the server is empty; but the tools themselves are pons's
work.

**Independent Test**: With dev running, a pons CI job reads `pons-access-ci` from the dev vault and
SSHes through `ssh-dev`. The dev outputs list the server's private address, tags and the secret ids
(never values) pons needs.

**Acceptance Scenarios**:

1. **Given** dev is running, **When** pons connects to `ssh-dev` with the `dev-ci` token, **Then** it
   reaches the server without a person logging in.
2. **Given** the `dev-ci` token, **When** it is presented to `code.appliedintelligent.com` or to any
   prod or uat hostname, **Then** Access refuses it.

---

### User Story 8 - Tests prove isolation and quiet state without touching the cloud (Priority: P1)

Automated tests on every pull request prove the dev stack uses the prod network and server modules,
uses dev's range, compartment and vault, has no peering, internet gateway or public address, has its
own NAT gateway, ignores the running state, creates the server stopped, tags everything, sends alarms
to `dev-alerts`, and puts Access in front of both hostnames.

**Why this priority**: The isolation must hold through every later change to dev or the modules.

**Independent Test**: Run the repository's test command; it passes. On a scratch branch, point dev at
the prod range, add a peering, give the server a public address, or drop the running-state exemption;
a test fails.

**Acceptance Scenarios**:

1. **Given** the dev stack, **When** the tests run, **Then** they assert the guards above.

---

### Edge Cases

- **Start and stop pressed at once, or start during the nightly stop**: runs on dev are serialised;
  the later one acts on the state the earlier one left.
- **The owner is working when the nightly stop fires**: dev stops; unsaved editor state on the server
  may be lost. The runbook says when the stop runs and that start brings dev back.
- **GitHub delays or skips the scheduled run**: scheduled jobs can start late or be dropped under
  load; the stop happens at the next run. A failed run notifies the owner; the tenancy budget alert
  is the backstop.
- **60 days without repository activity**: GitHub disables scheduled workflows; the runbook notes
  this. If dev was left running then, only the budget alert notices.
- **A configuration change recreates the server**: the new server starts stopped; anything stored
  only on the old boot disk is lost. Such a plan replaces dev's server and the PR says so. dev is
  not prod, so the `allow-destroy` label is not required, but the PR states the loss.
- **No Arm capacity on start**: the start fails plainly (US1); the owner retries later.
- **Free allowance**: dev, prod and a uat run together use exactly 4 cores and 24 GB; disk with dev is
  exactly 200 GB, so each uat run adds about 0.009 USD of disk. Prod's plan guard counts only prod
  servers and is unchanged; the tenancy budget alert is the cross-stack guard.
- **The 1 USD budget alert fires**: not expected from dev. It is treated as an incident; the invoice
  shows whether dev hours were billed (then the allowance is smaller than ruled, and the owner
  decides per constitution II).
- **The dev tunnel token leaks**: it opens only the dev hostnames, still behind Access; rotated by
  the same runbook step as prod tokens.
- **An agent on dev tries the internet**: allowed; dev's outbound traffic leaves through its own NAT
  gateway, never through prod's.
- **A server-level module change is planned on dev**: it was already tested on uat before merge
  (constitution VI).

## Requirements *(mandatory)*

### Functional Requirements

**Network and server**

- **FR-001**: dev MUST have its own network (10.30.0.0/16, private subnet 10.30.1.0/24) built by the
  prod network module unchanged, with its own NAT gateway and service gateway, no internet gateway,
  and no peering or route to prod or uat.
- **FR-002**: dev MUST have exactly one server, role `dev`, built by the prod server module from the
  dev stack's `servers` map: Arm shape, Ubuntu 24.04 for Arm, 1 core, 6 GB, 50 GB disk, no public
  address, legacy metadata off, display name `dev-dev`, tags `env = dev`, `role = dev`,
  `stack = dev`, `managed_by = "terra"`.
- **FR-003**: The dev server MUST read its tunnel token from the dev vault with its own identity at
  first boot; it MUST NOT be able to read any other environment's vault, and no credential MAY be in
  its boot data.
- **FR-004**: The dev stack MUST read no other stack's state except `global`'s outputs, and no stack
  MAY read dev's.

**Access**

- **FR-005**: dev MUST have one tunnel with two routes: `ssh-dev` to the server's SSH port and
  `code.appliedintelligent.com` to the coding web interface's local port, built with the prod tunnel
  module. The token MUST be stored as `server-dev-tunnel-token` in the dev vault and never be an
  output.
- **FR-006**: Both hostnames MUST be behind Cloudflare Access, built with the prod access module:
  the owner's email for people on both; a `dev-ci` service token on `ssh-dev` only, stored in the dev
  vault as `pons-access-ci`. Access MUST refuse any request without a login or a valid token.
- **FR-007**: No security list or security group in dev MAY allow inbound traffic from the internet.

**Running state and power control**

- **FR-008**: The server's running or stopped state MUST NOT be managed by the configuration: a plan
  MUST NOT propose to change it, and an apply MUST NOT start or stop it. The server MUST end its first
  creation (and any recreation) stopped.
- **FR-009**: A dev start/stop workflow MUST start or stop the dev server when the owner presses a
  button, and report the final state and, after a start, the hostnames to open. A button pressed on
  a server already in that state MUST succeed without change.
- **FR-010**: *Withdrawn 2026-12-28 (session 2026-12-28): dev runs non-stop; no scheduled stop.* Was: the same workflow MUST stop the dev server every night at 22:00 UTC, succeeding without change when dev is already stopped.
- **FR-011**: The start/stop workflow MUST use only the `dev-operator` credential (spec 001 FR-014, amended by
  this feature: power actions on dev instances, reading dev alarms, and suppressing dev alarms),
  run only from `main`, and receive no other credential. Runs on dev (start, stop, nightly, apply)
  MUST be serialised.
- **FR-012**: A failed start, stop or nightly stop MUST fail the run visibly and notify the owner.

**Change safety**

- **FR-013**: dev MUST be changed only through a pull request with a posted plan and an apply from
  `main` in CI with the everyday credential after the owner's go-ahead, as prod is. No dev apply MAY
  run from a laptop.
- **FR-014**: The weekly drift check MUST plan dev as well as global and prod; a non-empty dev plan
  is reported as drift. The running state MUST NOT appear in it (FR-008).

**Alerting**

- **FR-015**: The dev server MUST get the prod server alarms (down, CPU, memory, from the server
  module), each with a severity and runbook entry, sent to a separate low-priority `dev-alerts`
  channel (an email subscription to the owner, subject marked dev).
- **FR-016**: A stop requested by the button or the nightly run MUST NOT fire any alarm. The dev
  tunnel MUST NOT have a disconnect alert. A real failure while dev runs MUST still raise "down".
- **FR-017**: `code.appliedintelligent.com` and `ssh-dev` are not public sites and get no outside
  uptime monitor (constitution X covers public hostnames only).

**Handover**

- **FR-018**: dev's outputs MUST give pons the server's private address, its tags and the ids (never
  values) of the secrets pons reads. pons MUST be allowed to read `pons-access-ci` in the dev vault
  and nothing else there. (Amended by spec 011: through its identity `pons-uat-dev`; `pons` is
  production only.)

**Tests, proofs and cost**

- **FR-019**: Automated tests (plan only, no cloud access) MUST assert: dev uses the prod network,
  server, tunnel and access modules; dev's range, compartment and vault; no peering, internet gateway
  or public address; its own NAT gateway; the running state ignored and the server created stopped;
  required tags; alarms on `dev-alerts`; no tunnel disconnect alert; Access on both hostnames with
  `dev-ci` only on `ssh-dev`; and the tunnel token only in the dev vault.
- **FR-020**: After the first real apply, the following MUST be checked and recorded in
  `docs/proofs/`: the server is created stopped; start and stop by button; the nightly stop stops a
  running dev; plans with dev running and stopped are empty; the coding web interface and SSH work
  through Access for the owner and are refused without a login; pons reaches `ssh-dev` with `dev-ci`;
  the dev server cannot connect to the prod servers, the prod database or the AI database's range,
  and cannot read a prod or uat secret; the `dev-operator` credential is refused for anything but
  power actions on dev; a button stop raises no alarm; the first month's invoice shows no dev
  charge.
- **FR-021**: The spec and pull request MUST state the cost: 0 USD within the 4-core, 24 GB and
  200 GB allowance.

### Key Entities

- **dev environment**: one network and one server, permanent but stopped by default.
- **Running state**: running or stopped; changed only by the start/stop workflow and the nightly
  stop, never by plans or applies.
- **Start/stop workflow**: the owner's start and stop buttons and the nightly stop, using the
  `dev-operator` credential.
- **dev tunnel and Access applications**: `ssh-dev` and `code.appliedintelligent.com`, owner's email,
  plus the `dev-ci` token on `ssh-dev`.
- **dev alert channel**: `dev-alerts`, low priority, separate from `prod-alerts` and `uat-alerts`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The owner goes from pressing start to an open coding session in under 5 minutes
  (Arm capacity permitting).
- **SC-002**: 0 successful connections from dev to any prod server, the prod database or the AI
  database, and 0 successful reads of a prod or uat secret, in the post-apply checks.
- **SC-003**: 0 nights on which dev is still running one hour after the nightly stop time, apart
  from GitHub scheduling delays, which the next run catches.
- **SC-004**: 0 drift reports or plan changes caused by dev being running or stopped.
- **SC-005**: 0 alarms raised by a stop requested through the button or the nightly run.
- **SC-006**: 0 successful actions by the `dev-operator` credential other than starting and stopping
  dev and suppressing its alarms.
- **SC-007**: dev adds 0 USD to the monthly invoice, whether or not it ran.

## Assumptions

- From spec 001, already in place: the `ai/dev` compartment, the dev vault, the dev server identity
  that reads only the dev vault, the everyday credential's rights in `ai:dev`, and the `dev-operator`
  credential (read instances, power actions only, in `ai:dev`) held in the `dev-operator` GitHub
  environment. If the everyday credential lacks a right dev needs, bootstrap adds it in this
  feature.
- One NAT gateway per VCN works (settled 2026-12-08 when uat got its own), so dev gets its own with no
  limit increase.
- Disk is 50 GB, OCI's minimum boot volume, not the brainstorm's 47 GB.
- Cloudflare pieces for dev live in the dev stack, applied from `main` like prod's, so dev owns its
  hostnames; global's check for records not in code accepts them.
- The coding web interface (T3 Code), Node, git and agent tools are installed by pons's `dev` role;
  terra only routes the hostname to the local port pons's role uses, an input to the dev stack.
- The low-priority channel is an email subscription to the owner, as uat's.
- The "AI database" is the AI PostgreSQL named in the constitution. It does not exist yet; dev's
  isolation from it follows from dev being unpeered with prod, and the proof checks the prod address
  range as a whole.
- The start/stop buttons are GitHub workflow runs started by hand from `main`; the nightly stop is a
  scheduled run of the same workflow. GitHub schedules are in UTC.
- A separate dev budget is out of scope; the tenancy budget is the guard.
- Out of scope: pons's `dev` role and the tools on the server; any change to prod, uat or the
  modules' behaviour.
