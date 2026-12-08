# Feature Specification: First Prod Servers — app and workers behind Cloudflare

**Feature Branch**: `004-prod-servers`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Create the two production servers, app and workers, sized from a
single servers list that is the only place servers are added, removed or resized. The plan must
refuse any change that takes the servers beyond the free allowance of 2 cores, 12 GB of memory and
200 GB of disk. No server has a public address or accepts connections from the internet. Each
server joins its own Cloudflare tunnel using a token that it fetches at boot from a prod secret
store using its own identity, so no credential sits in its boot data. The owner and CI reach SSH,
and the monitoring dashboard, only through Cloudflare Access: the owner's email for people, a
service token for CI. The main site and staging site names point to the app server's tunnel;
nobody uses them yet. Every server gets down, CPU and memory alarms, every tunnel gets a disconnect
alert, and every public site gets an outside uptime monitor, all in this same change. Creation
retries automatically when the provider has no capacity. Tests prove that oversized servers are
rejected, that no server is public and that required tags are present. Checks after apply prove
that SSH through Access works, that a test page responds through the tunnel, and that non-prod
servers cannot read prod tokens. The cost is zero."

## Clarifications

### Session 2026-12-07

- Q: The sites serve nothing until pons installs the web server, so an active uptime monitor alerts
  from the first minute. How do the site monitors start? → A: Created paused; one input turns them
  on, set by the pons brief that serves the sites (FR-022).

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (servers, tunnels, hostnames, Access, alarms, monitors). `global` loses the adopted apex record of appliedintelligent.com, which moves to prod as the main site's tunnel route; global's check for records not in code must accept the hostnames prod owns. `bootstrap` only if a credential lacks a right this brief needs (for example a Cloudflare notification right, or the outside-monitor service's credential); the prod servers' right to read their own environment's secrets already exists (spec 001 server identities). |
| Resources added | In prod: 2 servers (`app` 1 core, 6 GB, 50 GB disk; `workers` 1 core, 6 GB, 100 GB disk), each in the `internal` security group and `app`/`workers` also in `db-client`; 2 Cloudflare tunnels (one per server) with their routes; 2 tunnel tokens stored as secrets in the prod vault; hostnames `ssh-app`, `ssh-workers`, `grafana`, `appliedintelligent.com` and `staging.appliedintelligent.com`; Cloudflare Access applications for `ssh-app`, `ssh-workers` and `grafana` with one policy for the owner's email and one for a CI service token; one CI Access service token; OCI alarms per server (down, CPU, memory) on a prod notification topic; a tunnel-disconnected alert per tunnel; one outside uptime monitor per public site (2). |
| Resources changed | The apex record of appliedintelligent.com (today an unused address record, adopted in spec 002) is replaced by the route to the app tunnel. No other existing record changes. |
| Monthly cost | 0 USD. Servers use 2 cores, 12 GB and 150 GB in total, inside the free allowance under its strictest reading; tunnels, Access (under 50 users), notification topics and alarms within free limits, and the outside-monitor service's free plan (2 of 10 monitors) carry no charge. |
| uat test required | Normally yes (server-level change). Waived by the recorded constitution exception "VI: uat test for server-level changes" (first prod network and prod server changes), because the uat stack does not exist yet. The exception ends when the uat stack and its workflow are merged. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Two prod servers exist, sized from one list, inside the free allowance (Priority: P1)

The owner needs the two servers the business runs on: `app` for the sites and `workers` for jobs
and monitoring. Both are defined as entries in one servers list, which is the only place a server
is added, removed or resized. A change that would take the servers past the free allowance (2
cores, 12 GB of memory, 200 GB of disk in total) is refused at plan time, before anything is
created or billed.

**Why this priority**: Nothing else in this brief (tunnels, access, alarms) has anything to attach
to until the servers exist, and the free allowance is a hard business constraint.

**Independent Test**: Plan the prod stack and confirm it adds exactly the two servers with the
stated sizes. Change one entry so totals exceed a limit and confirm the plan fails with a message
naming the limit. After the apply, read the servers back and confirm sizes, image family, missing
public address and tags.

**Acceptance Scenarios**:

1. **Given** the servers list holds `app` (1 core, 6 GB, 50 GB) and `workers` (1 core, 6 GB,
   100 GB), **When** the prod stack is applied, **Then** both servers run on the free Arm shape with
   Ubuntu 24.04 for Arm, in the planned subnets, with those sizes.
2. **Given** a change that brings the total to more than 2 cores, more than 12 GB or more than
   200 GB, **When** the plan runs, **Then** it fails before any change, naming the exceeded limit.
3. **Given** a new server entry within the limits, **When** it is added to the list, **Then** its
   server, tunnel, hostnames, security-group membership, alarms and tags all appear in the plan with
   no other code change.
4. **Given** a disk below the minimum boot size (50 GB), **When** the plan runs, **Then** it fails
   naming the server.

---

### User Story 2 - No server can be reached from the internet (Priority: P1)

Servers have no public address and nothing on the internet can open a connection to them. The
only ways in are the Cloudflare tunnels the servers open outward, and the break-glass bastion from
spec 003. The servers' old-style metadata endpoint, which can leak credentials, is switched off.

**Why this priority**: Zero public exposure is a core constitutional rule; the servers are the first
thing that could break it.

**Independent Test**: After the apply, read each server's network attachment back and confirm no
public address exists and the legacy metadata endpoint is off; confirm the servers' security groups
still hold no inbound rule from the internet. Automated tests assert the same on the planned
configuration.

**Acceptance Scenarios**:

1. **Given** the servers exist, **When** their network attachments are read, **Then** none has a
   public address.
2. **Given** the servers exist, **When** their instance settings are read, **Then** the legacy
   metadata endpoint is disabled on each.
3. **Given** the servers' security groups, **When** they are read, **Then** no inbound rule has a
   source outside the network (spec 003 rules still hold).

---

### User Story 3 - Each server joins its own tunnel without any credential in its boot data (Priority: P1)

Each server has its own Cloudflare tunnel. The tunnel's token is stored as a secret in the prod
vault. At first boot, the server reads its own token from the vault using the server's own cloud
identity, then installs and starts the tunnel program with it. Nothing secret is written into the
server's boot data, so reading the boot data or the cloud console never reveals a token. Servers
in uat or dev cannot read prod's tokens.

**Why this priority**: Every path into the servers (sites, SSH, dashboard) runs through these
tunnels; keeping the token out of boot data closes a known credential leak.

**Independent Test**: After the apply, confirm each tunnel shows as connected from its own server.
Read each server's boot data and confirm it contains no token. Confirm the vault holds one token
secret per server, and that the secret-read rule for uat and dev servers names only their own
compartments.

**Acceptance Scenarios**:

1. **Given** a server boots for the first time, **When** its boot step runs, **Then** it fetches
   its own tunnel token from the prod vault with its instance identity and its tunnel connects.
2. **Given** the server's boot data, **When** it is read in the console or through the API, **Then**
   it holds no token or other credential.
3. **Given** a server in uat or dev, **When** it tries to read a prod tunnel token, **Then** the
   request is denied.
4. **Given** the boot step, **When** it is reviewed, **Then** it does only one job: fetch the token,
   install the tunnel program and start it (constitution VIII).

---

### User Story 4 - The owner and CI reach SSH and the dashboard only through Access (Priority: P1)

The owner opens SSH to `app` or `workers` through `ssh-app` and `ssh-workers`, and the monitoring
dashboard through `grafana`, after logging in to Cloudflare Access with their email. CI (pons's
deploys) reaches SSH with a Cloudflare Access service token instead of a login. Anyone else is
stopped by Cloudflare before any request reaches a server.

**Why this priority**: Without it nobody can deploy or administer the servers; pons cannot start.

**Independent Test**: From the owner's laptop, SSH to each server through its Access hostname after
an email login. From a CI job, SSH with the service token. From a browser that is not logged in, and
with no token, confirm Access refuses each hostname.

**Acceptance Scenarios**:

1. **Given** the owner logs in to Access with their email, **When** they SSH to `ssh-app` or
   `ssh-workers`, **Then** the session reaches the server's SSH service through its tunnel.
2. **Given** a CI job presents the CI service token, **When** it connects to either SSH hostname,
   **Then** it gets through Access without a person logging in.
3. **Given** a request without a login or token, or with another email, **When** it reaches any of
   the three protected hostnames, **Then** Access refuses it and nothing reaches the server.
4. **Given** `grafana`, **When** the owner opens it after logging in, **Then** the request reaches
   the `workers` server's dashboard port through the workers tunnel (the dashboard itself is
   installed later by pons).

---

### User Story 5 - The main and staging sites route to the app server (Priority: P2)

`appliedintelligent.com` and `staging.appliedintelligent.com` are routed through the app server's
tunnel, ready for pons to serve the sites. Nobody uses either name today, so they are repointed
directly, with no migration. Both are public: no Access in front.

**Why this priority**: The sites have no users yet; the routes are needed before pons can serve
them, but nothing breaks if they come a little later.

**Independent Test**: Start a temporary test page on the app server (by hand, over SSH) on the port
the sites route to. Fetch both site names from outside and confirm the test page answers through
Cloudflare. Stop the test page.

**Acceptance Scenarios**:

1. **Given** the routes exist and a test page runs on the app server, **When** either site name is
   fetched from the internet, **Then** the test page answers through Cloudflare.
2. **Given** the apex record of appliedintelligent.com was an unused address record adopted in
   spec 002, **When** this brief is applied, **Then** that record is replaced by the tunnel route,
   and the domain's mail, verification and other records are unchanged.
3. **Given** no test page runs, **When** a site name is fetched, **Then** Cloudflare answers with an
   origin error, and no request reaches anything but the app server's tunnel.

---

### User Story 6 - Nothing runs unwatched (Priority: P1)

In the same change that creates the servers: each server gets alarms for being down, for high CPU
and for high memory, delivered by email to the owner; each tunnel gets an alert when it
disconnects; each public site gets an outside uptime monitor that checks it from the internet. Every
alarm carries a severity and names its runbook entry.

**Why this priority**: The constitution requires alerting in the same change as the resource; a
server that fails silently is the failure the business cannot afford.

**Independent Test**: After the apply, list the alarms, tunnel alerts and uptime monitors and
confirm one of each kind per server, tunnel and site, with severity and runbook link. Stop a server
by hand (or its tunnel program) and confirm the down alarm and the tunnel alert reach the owner;
start it again and confirm they clear.

**Acceptance Scenarios**:

1. **Given** the servers exist, **When** alarms are listed, **Then** each server has a down, a CPU
   and a memory alarm, each with a severity and a runbook entry, sending to the owner's email.
2. **Given** a tunnel disconnects, **When** the outage lasts past the alert's wait time, **Then** the
   owner is notified.
3. **Given** the two public sites, **When** monitors are listed, **Then** each has one outside uptime
   monitor, created paused until the sites are served (FR-022).
4. **Given** `docs/runbook.md`, **When** an alert fires, **Then** its runbook entry says what it means
   and what to do.

---

### User Story 7 - Creation survives the cloud running out of Arm capacity (Priority: P2)

Oracle often answers "out of host capacity" when Arm servers are created in busy regions. When that
happens, the apply retries on its own, trying other availability domains in the region, instead of
failing and leaving the owner to retry by hand.

**Why this priority**: It only matters when a server is created or replaced, which is rare, but then
it often matters a lot.

**Independent Test**: Tests show the availability domain is chosen from an input, not fixed. The
apply pipeline's retry logic is exercised by its own test or a dry run; a real capacity error is
recorded if it happens during the first apply.

**Acceptance Scenarios**:

1. **Given** server creation fails with an out-of-capacity error, **When** the apply pipeline sees
   it, **Then** it retries a limited number of times with a wait, moving to the next availability
   domain where the region has more than one.
2. **Given** any other error, **When** the apply fails, **Then** it is not retried.
3. **Given** the retries are used up, **When** the apply still fails, **Then** the pipeline fails
   with the capacity error plainly shown, and nothing half-created is left unrecorded in state.

---

### User Story 8 - Tests prove the guards without touching the cloud (Priority: P1)

Automated tests on every pull request prove that oversized servers are rejected, that no server is
public or has the legacy metadata endpoint on, that every server carries the required tags, and that
no boot data holds a secret.

**Why this priority**: The servers list will be edited by hand for years; the tests are what stop a
typo from costing money or exposing a server.

**Independent Test**: Run the repository's test command; it passes. On a scratch branch, raise a
server past each limit, set a public address, remove a tag, and put a token in boot data; confirm
each makes a test or the plan fail.

**Acceptance Scenarios**:

1. **Given** servers whose totals exceed 2 cores, 12 GB or 200 GB, **When** the tests run, **Then**
   each case fails the plan with a message naming the limit.
2. **Given** the module and the prod stack, **When** the tests run, **Then** they assert no public
   address, legacy metadata off, required tags present, the Arm shape and image family, and boot data
   free of secrets.

---

### Edge Cases

- **A resize makes the total exceed a limit**: the plan fails before anything changes (Story 1).
- **Two disks together exceed 200 GB, though each is valid**: the plan fails on the total.
- **Oracle confirms a larger free allowance later**: the owner raises the limit inputs (constitution
  II); the servers list does not change.
- **The image is updated by Oracle**: a newer image never replaces a running server; new servers use
  the latest image (constitution VI `ignore_changes`).
- **The boot data is changed later**: it never replaces or reboots a running server; it applies to
  new servers only.
- **A server restarts**: its tunnel program starts again with the token already on the server; the
  vault is read only at first boot.
- **A tunnel token is rotated**: the owner starts the apply with the token's secret named for
  replacement (no code change). The tunnel's routes and names follow automatically, and the server
  picks up the new token from the vault through a documented runbook step. The server is never
  rebuilt.
- **The vault or the secret is unreachable at first boot**: the tunnel never connects. A tunnel
  that has never connected is "inactive", not "down", so no alert fires. The post-apply check that
  every tunnel is connected (FR-023) catches it, and runbook `tunnel-down` covers the retry. The
  token is never put in boot data as a fallback. A later disconnect of a running tunnel does alert
  (FR-017).
- **Cloudflare is down**: Access and tunnels are down too; break-glass is the bastion from spec 003,
  whose first real session is proved in this brief (spec 003 T048).
- **A third server is added later that is neither app nor workers**: it joins `internal` but not
  `db-client` (spec 003).
- **The CI service token expires or leaks**: it is rotated by a runbook step; Access policies refer
  to the token, so rotation does not reopen anything.
- **Global's check for records not in code sees the prod hostnames**: it must treat them as owned by
  prod, not as unmanaged; otherwise every global plan and drift check fails.
- **Replacing a prod server** (for example a shape family change): blocked by the `allow-destroy`
  guard; resizing cores and memory happens in place.
- **The uptime monitors check sites that serve nothing yet**: they start paused and are turned on
  when pons serves the sites (FR-022); until then a site outage is not watched, which is accepted
  because nobody uses the sites.

## Requirements *(mandatory)*

### Functional Requirements

**Servers and the servers list**

- **FR-001**: A single server module MUST create one server from one entry of a servers list; prod
  MUST define `app` (1 core, 6 GB, 50 GB disk) and `workers` (1 core, 6 GB, 100 GB disk) in that
  list, and the list MUST be the only place servers are added, removed or resized. Each entry's
  server, tunnel, hostnames, security-group membership, alarms and tags MUST derive from it.
- **FR-002**: Every server MUST use the free Arm shape and Ubuntu 24.04 for Arm, found by lookup, not
  a fixed id; the disk MUST be at least 50 GB.
- **FR-003**: The prod plan MUST fail (not merely warn) when the servers' total cores exceed the
  free-core limit (2), total memory exceeds the free-memory limit (12 GB), or total disk exceeds
  200 GB. The limits MUST be inputs the owner can raise only after confirming a larger allowance.
- **FR-004**: Each entry's size inputs MUST be validated (whole cores at least 1, memory in whole GB
  within the shape's allowed ratio, disk at least 50 GB), and an invalid value MUST fail the plan
  with a message naming the server and input.
- **FR-005**: Servers MUST be placed per the build guide: `app` in the app subnet, `workers` in the
  data subnet. Every server joins `internal`; `app` and `workers` also join `db-client`.
- **FR-006**: No server MAY have a public address, and the legacy metadata endpoint MUST be
  disabled on every server.
- **FR-007**: A later image or boot-data change MUST NOT replace or reboot a running server.

**Tunnels and boot**

- **FR-008**: Each server MUST have its own Cloudflare tunnel; its token MUST be stored as a secret
  in the prod vault, and MUST NOT appear in boot data, outputs shown in plans, or logs.
- **FR-009**: The boot step MUST do only one job: read the server's own tunnel token from the prod
  vault with the server's instance identity, then install and start the tunnel program with it.
- **FR-010**: Only prod servers MAY read prod secrets: the read rule for prod servers names the prod
  compartment only, and uat and dev servers' rules name only their own compartments.

**Hostnames and Access**

- **FR-011**: The `app` tunnel MUST route `appliedintelligent.com` and
  `staging.appliedintelligent.com` to the app server's web port, and `ssh-app` to its SSH port. The
  `workers` tunnel MUST route `ssh-workers` to its SSH port and `grafana` to its dashboard port.
- **FR-012**: `ssh-app`, `ssh-workers` and `grafana` MUST each sit behind a Cloudflare Access
  application whose policies admit only the owner's email (people) and the CI service token
  (`ssh-*` only); everything else is refused at Cloudflare.
- **FR-013**: The two site names MUST be public (no Access) and route only through the app tunnel.
  The existing apex address record of appliedintelligent.com MUST be replaced by the tunnel route;
  no other existing record changes.
- **FR-014**: Each hostname MUST be owned by exactly one stack, and global's check for records not
  in code MUST NOT fail because of hostnames owned by prod.
- **FR-015**: One CI Access service token MUST be created; its secret MUST leave terra only as a
  sensitive output or vault secret for pons and CI, never in plain text.

**Alerting (same change)**

- **FR-016**: Each server MUST have a down alarm, a CPU alarm and a memory alarm in OCI, sending to
  the owner's email through a notification topic.
- **FR-017**: Each tunnel MUST have a Cloudflare alert that notifies the owner when it disconnects.
- **FR-018**: Each public site MUST have an outside uptime monitor on the free plan of the outside
  monitoring service.
- **FR-019**: Every alarm, alert and monitor MUST carry a severity and name its entry in
  `docs/runbook.md`, and the runbook MUST gain those entries.

**Capacity**

- **FR-020**: Server creation MUST retry automatically on an out-of-capacity error, a limited number
  of times with a wait, moving across availability domains when the region has more than one; other
  errors MUST NOT be retried.

**Tests, checks and proofs**

- **FR-021**: Automated tests (plan only, no cloud access) MUST cover the server module and the prod
  stack and assert: oversized totals are rejected (each limit); invalid sizes are rejected; no public
  address; legacy metadata off; the free Arm shape and image family; required tags (`env`, `role`,
  `stack`, `managed_by = "terra"`) on every server; boot data free of secrets; the tunnel routes and
  Access policies as in FR-011–FR-012.
- **FR-022**: The outside uptime monitors for the two sites MUST be created paused, because the
  sites serve nothing until pons installs the web server. One input per environment turns them on;
  the pons brief that serves the sites MUST set it, and the runbook MUST say so. A paused monitor
  still counts as created (in code, with severity and runbook entry).
- **FR-023**: After the first apply, the following MUST be checked and recorded in `docs/proofs/`:
  SSH through Access works for the owner (both servers) and with the CI token; a temporary test page
  on the app server answers through both site names; boot data holds no token; a uat or dev server
  cannot read a prod token (by the read rules now, and by a real attempt once a uat server exists);
  each server's tunnel is connected; a fresh plan shows no changes; and the spec 003 bastion session
  test (T048) is run against a real server.
- **FR-024**: Every resource MUST carry the tags `env`, `stack`, `managed_by = "terra"` and, for
  servers, `role`; server display names MUST be `<env>-<role>` (`prod-app`, `prod-workers`).
- **FR-025**: The server module MUST expose the outputs pons needs: private addresses by server,
  server ids, tunnel ids, and the vault secret ids of the tunnel tokens and CI service token (ids,
  never values).
- **FR-026**: The pull request MUST cite the recorded constitution exception for the uat test and
  state the monthly cost (0 USD).

### Key Entities

- **Servers list**: the single list of servers for an environment (name/role, cores, memory, disk,
  subnet); everything per-server derives from it.
- **Server**: a prod Arm machine with no public address, its own identity and its own tunnel.
- **Free-allowance limits**: cores, memory and disk totals the plan refuses to exceed.
- **Tunnel**: a server's outward connection to Cloudflare, with its routes; one per server.
- **Tunnel token secret**: the tunnel's credential, kept in the prod vault and read by its server at
  first boot.
- **Hostname**: a public name routed through a tunnel: site names (public) or admin names (behind
  Access).
- **Access application and policies**: the gate in front of admin hostnames: the owner's email for
  people, a service token for CI.
- **Alarm / alert / monitor**: server alarms (down, CPU, memory), tunnel-disconnected alerts, outside
  uptime monitors; each with a severity and runbook entry.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the apply, 2 prod servers run, using 2 cores, 12 GB and 150 GB in total; 100% of
  over-limit cases in the tests fail the plan and 0 valid cases fail.
- **SC-002**: 0 servers have a public address or the legacy metadata endpoint on.
- **SC-003**: 0 credentials appear in any server's boot data, plan output or logs; 2 tunnel tokens
  exist, each only in the prod vault and on its own server.
- **SC-004**: The owner reaches SSH on both servers and the dashboard hostname in under 1 minute
  after an email login; CI reaches SSH with its token without a person; 100% of requests without a
  login or token are refused at Cloudflare.
- **SC-005**: A test page on the app server answers through both site names from the internet.
- **SC-006**: Each server has 3 alarms, each tunnel 1 disconnect alert, each public site 1 outside
  monitor; a stopped server or tunnel notifies the owner within 10 minutes.
- **SC-007**: A uat or dev server's attempt to read a prod token is denied (0 successes).
- **SC-008**: A fresh plan after the apply reports 0 changes, and the weekly drift check stays clean.
- **SC-009**: Adding a third server within limits needs a change to the servers list only (0 other
  code changes).
- **SC-010**: The feature adds 0 USD to the monthly bill.

## Assumptions

- The prod network, security groups and bastion from spec 003 exist and are unchanged by this brief,
  except that servers join their groups.
- Free allowance is read strictly: 2 cores and 12 GB of Arm, and 200 GB of disk across always-on
  servers (constitution II). The database's storage is not counted here.
- The prod servers' right to read secrets in the prod compartment already exists (spec 001 server
  identities, one rule per environment naming only its own compartment); the brief's "prod-wide
  secret read rule" is therefore already in place and is verified, not added.
- No uat or dev server exists yet. "Non-prod servers cannot read prod tokens" is proved now from the
  read rules, and by a real attempt in the uat brief.
- The owner's email for Access is the same address used for alerts; it is passed as a secret input,
  never written in code.
- The outside monitoring service needs an API credential the owner creates and stores as a CI
  secret; whether a read-only credential exists for plans and the drift check is settled in planning.
- The region (Frankfurt) has three availability domains, so capacity retries can move between them.
- Alarm thresholds start at CPU above 80% and memory above 90%, each sustained for 15 minutes, and
  "down" when the server stops reporting for 5 minutes; they are tuned later in code.
- `grafana` routes to the workers server's dashboard port; the dashboard itself is installed by pons
  (out of scope). Until then the hostname answers with an origin error behind Access.
- The web port on the app server is where pons's web server will listen (80); the temporary test
  page uses the same port.
- The sites' Better Stack monitors and the tunnel alerts count toward free plans (2 of 10 monitors).
- Out of scope: software on servers beyond the tunnel program (pons); MySQL (brief 6); media buckets
  (brief 7); the Alertmanager heartbeat and status page (brief 9); uat and dev servers.
