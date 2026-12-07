# Feature Specification: Prod Network — Reusable Private Network Module

**Feature Branch**: `003-prod-network`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Create the production network as a reusable building block that the
uat and dev environments will use unchanged. It is a private network with an app subnet and a data
subnet and no route in from the internet. Servers go out to the internet through NAT and reach
Oracle services privately. Prod servers may talk to each other freely, and the managed database
accepts connections only from the app and workers servers. The cloud's default security rules,
which open SSH to the whole internet, must be taken over and emptied. A break-glass bastion service
is enabled, with no standing sessions. Automated tests prove there is no internet entry point, no
inbound rule from the internet, and that invalid address ranges are rejected. The prod environment
joins the weekly drift check. Because prod runs nothing yet, this brief and the next carry a
recorded exception from the uat test rule, which ends when the uat environment exists. The cost is
zero."

## Clarifications

### Session 2026-12-07

- Q: How do uat and dev reach the internet, given the region allows one NAT gateway and the owner
  chose not to raise it? → A (superseded by research R1, next entry): Build shared egress now. A small hub network holds the region's only
  NAT gateway; prod (now) and uat and dev (later) attach to it through a dynamic routing gateway,
  with no route between environments. This needs a constitution amendment to IV ("no peering").
  Planning must first confirm the cloud supports this routing (FR-005).
- Q: (Planning, research R1) The cloud's documentation rules out the hub: a NAT gateway serves only
  its own network, and a peered network cannot use it. What now? → A: Prod gets its own NAT gateway
  (the region's one allowed). How uat and dev reach the internet is decided in their own briefs. The
  hub, the constitution amendment and the bootstrap change are dropped. The owner also considered
  running NAT on a prod server and rejected it: it would give uat and dev a network path to prod
  (constitution IV).
- Q: Which source addresses may open a bastion session? → A: One placeholder address that nobody
  uses. In an incident the owner widens it to their current address by pull request (FR-011).

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (new root, its own state key). The weekly drift check gains `prod`. No change to `global` or `bootstrap`: the everyday plan and apply credentials already cover the network and bastion resource families in the prod compartment (spec 001). |
| Resources added | In the prod compartment: one private network (10.10.0.0/16) with no internet gateway; an app subnet (10.10.1.0/24) and a data subnet (10.10.2.0/24), both private; a NAT gateway (the region's only one); a service gateway to Oracle services; one route table per subnet; the network's default security list taken over and emptied, and its default route table and default DHCP options taken over unchanged in meaning (no routes; the network's own resolver); three per-workload security groups (`internal`, `db-client`, `mysql`); one bastion with no sessions (every network built with the module gets one). |
| Resources changed | None existing. The default security list, route table and DHCP options are created by the cloud with the network and immediately brought under code: the list with no rules, the route table with no routes. |
| Monthly cost | 0 USD. The networks, subnets, route tables, security lists and groups, NAT gateway, service gateway and bastion service carry no charge; outbound data stays far below the free 10 TB a month. Nothing in this brief runs a server. |
| uat test required | Normally yes (network change). Waived by the recorded constitution exception "VI: uat test for server-level changes" (first prod network and prod server changes), because prod runs nothing yet and the uat stack does not exist. The exception ends when the uat stack and its workflow are merged. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Prod has a private network that nothing on the internet can enter (Priority: P1)

The owner needs a home for the prod servers and database that the internet cannot reach at all.
The prod network has an app subnet and a data subnet, both private: nothing placed in them can get
a public address, there is no gateway that lets traffic in from the internet, and no security rule
anywhere in the network accepts traffic from the internet. Servers placed there later can still go
out to the internet (for OS updates and image pulls) and reach Oracle services (object storage,
vault) without crossing the internet.

**Why this priority**: Every later brief (servers, database, tunnels) needs this network, and the
constitution's zero-public-exposure rule is set here, once, for every environment.

**Independent Test**: Plan the prod stack and confirm it adds only network resources. After the
apply, read the network back from the cloud and confirm: no internet gateway exists, both subnets
forbid public addresses, each subnet's routes send internet traffic to the NAT gateway and Oracle
services traffic to the service gateway, and no security list or security group holds a rule whose
source is the internet. A plan right after shows no changes.

**Acceptance Scenarios**:

1. **Given** no prod network exists, **When** the prod stack is applied, **Then** one private
   network 10.10.0.0/16 exists with an app subnet 10.10.1.0/24 and a data subnet 10.10.2.0/24,
   both refusing public addresses, and with no internet gateway.
2. **Given** the network exists, **When** a resource in either subnet sends traffic to the
   internet, **Then** its route leads to the NAT gateway; **When** it sends traffic to Oracle
   services in the region, **Then** its route leads to the service gateway.
3. **Given** the network exists, **When** every security list and security group in it is read
   back, **Then** none has an inbound rule from `0.0.0.0/0`, `::/0` or any other address outside
   the network.
4. **Given** the apply has finished, **When** a fresh plan runs, **Then** it reports no changes.

---

### User Story 2 - The cloud's open-SSH default is taken over and emptied (Priority: P1)

When the cloud creates a network it also creates a default security list that allows SSH from the
whole internet. The owner wants that list brought under code the moment it exists, with every rule
removed, so the open-SSH rule never applies to anything and cannot quietly return.

**Why this priority**: It is the one internet-facing rule this brief would otherwise leave behind,
and it would break the zero-public-exposure rule the instant a server joins the network.

**Independent Test**: After the apply, read the network's default security list and confirm it
holds no ingress rules and no egress rules. Add a rule to it by hand in the console, run the drift
check, and confirm it fails and reports the rule; revert the hand change.

**Acceptance Scenarios**:

1. **Given** the network has just been created, **When** the same apply finishes, **Then** its
   default security list exists under code with zero rules.
2. **Given** someone adds a rule to the default security list by hand, **When** the next plan or
   drift check runs, **Then** it shows the rule being removed and the drift check fails.

---

### User Story 3 - Servers talk freely to each other; the database only to app and workers (Priority: P1)

Prod servers need to talk to each other on any port (app to workers, monitoring, internal
services). The managed database that a later brief places in the data subnet must accept
connections only from the `app` and `workers` servers, on the database port, and from nothing else
— not from other servers that may join prod later, and never from outside the network.

**Why this priority**: The database rule is the only thing standing between a future extra server
(or a mistake) and the main database; it must exist before the database does.

**Independent Test**: After the apply, read the two security groups back. Confirm `internal`
allows all traffic between its own members and nothing from elsewhere, and `mysql` allows only the
database port and only from the security group that the server brief attaches to `app` and
`workers`. Automated tests confirm the same on the planned configuration without touching the
cloud.

**Acceptance Scenarios**:

1. **Given** the `internal` group, **When** its rules are read, **Then** it allows all protocols
   from members of `internal` and has no other inbound source.
2. **Given** the `mysql` group, **When** its rules are read, **Then** it allows inbound TCP 3306
   only from `db-client` (the group the server brief gives to `app` and `workers`), and nothing else.
3. **Given** a server later added to prod that is neither `app` nor `workers`, **When** it is
   placed in the network by the server brief, **Then** it can reach other servers but not the
   database, because it is not in `db-client`.

---

### User Story 4 - Break-glass access exists but is never open (Priority: P2)

If Cloudflare is down, the owner still needs a way into a prod server. A bastion service is enabled
on the prod network so that the owner can open a short, time-limited session when needed. terra
creates no sessions; none exist unless the owner opens one by hand during an incident, and any
session ends on its own.

**Why this priority**: It is only used when the normal path (Tunnel + Access) fails, and no server
exists to reach yet, but it must be in place before servers rely on it.

**Independent Test**: After the apply, read the bastion back and confirm it targets the prod
network, its maximum session length is the agreed limit, its client allow-list matches FR-011, and it has zero sessions. The planned configuration contains no session resource.

**Acceptance Scenarios**:

1. **Given** the apply has finished, **When** the bastion is read back, **Then** it exists in the
   prod compartment, targets the prod network and lists zero active sessions.
2. **Given** the code, **When** it is reviewed or tested, **Then** it defines no bastion session.
3. **Given** a session is opened by hand during an incident, **When** its time limit passes,
   **Then** it ends on its own, and it never appears as drift because sessions are not managed.
4. **Given** the security groups, **When** they are read, **Then** SSH into prod servers is allowed
   only from the bastion's own address inside the network, never from the internet.

---

### User Story 5 - Tests prove the network's safety rules without touching the cloud (Priority: P1)

The owner wants the safety rules checked by automated tests on every pull request, so that a future
change that adds an internet gateway, an internet-facing rule or a bad address range fails before
anyone reviews a plan. The same module is what uat and dev will use, so the tests protect every
environment.

**Why this priority**: The network module is reused unchanged by uat and dev; a mistake in it would
spread to every environment. Tests are the cheapest guard.

**Independent Test**: Run the repository's test command. Tests pass on the module and on the prod
stack. Then, on a scratch branch, add an internet gateway, add an inbound rule from `0.0.0.0/0`, and
pass an invalid network range; confirm each makes a test (or the plan's validation) fail.

**Acceptance Scenarios**:

1. **Given** the module and the prod stack, **When** the tests run, **Then** they assert that no
   internet gateway exists, that no subnet allows public addresses, that no security list or group
   has an inbound rule from outside the network, and that the default security list is empty.
2. **Given** an invalid range (not a valid address block, a subnet outside the network, overlapping
   subnets, a network outside the private ranges, or a prefix wider or narrower than allowed),
   **When** it is passed to the module, **Then** the plan fails with a clear message naming the
   input.
3. **Given** a change that adds an internet gateway or an internet-facing rule, **When** tests run
   in CI, **Then** they fail and the pull request cannot pass checks.

---

### User Story 6 - Changes made to prod outside code are caught within a week (Priority: P2)

The weekly drift check, which today plans only the global stack, also plans prod with read-only
credentials. Any hand change to the prod network fails the check and is recorded on the single open
`drift` issue, exactly as for global.

**Why this priority**: The constitution requires prod in the drift check; it has nothing to watch
until the network exists.

**Independent Test**: Run the drift check by hand with a clean prod stack and confirm it passes
for both global and prod. Change a security-group rule by hand, run it again, confirm the prod part
fails and the `drift` issue holds the prod plan; revert the hand change.

**Acceptance Scenarios**:

1. **Given** prod matches the code, **When** the weekly check runs, **Then** both global and prod
   pass and no issue is touched.
2. **Given** a prod network object was changed by hand, **When** the check runs, **Then** it fails
   and the single `drift` issue receives the prod plan.
3. **Given** the prod plan errors, **When** the check runs, **Then** it fails; it is never reported
   as clean.

---

### Edge Cases

- **The cloud recreates or alters the default security list** (for example after a console edit):
  the next plan shows rules being removed and the drift check fails; the owner reverts by applying
  the code.
- **Path-MTU messages from the internet**: the cloud's default list also allows certain ICMP
  messages from the internet. They are removed with everything else; the rule "no inbound from the
  internet" has no exception for ICMP. ICMP inside the network stays allowed through `internal`.
- **The prod network range or a subnet range is changed in code later**: changing a subnet range
  replaces the subnet, which is a data-bearing change (constitution VI); the replacement is blocked
  by the `allow-destroy` guard and needs an explicit agreement and a rollback path.
- **A future server is not `app` or `workers`**: it joins `internal` but not `db-client`, so it cannot reach the database (Story 3).
- **The region allows only one NAT gateway**: prod uses it. A second network built with the module
  (uat, dev) fails at apply until the limit is raised or their briefs choose another way out; that
  decision belongs to those briefs, not here.
- **The bastion is needed while Cloudflare is down**: the owner opens a session by hand in the
  console; GitHub and OCI do not depend on Cloudflare, so a change to the bastion's allow-list can
  still be applied if needed.
- **Someone opens a bastion session and forgets it**: it ends at the maximum session length; it is
  never drift because sessions are not managed.
- **The drift check runs while a prod apply holds the lock**: it waits or fails; it never plans
  without the lock.
- **A bastion session is blocked by the empty default security list**: Oracle's documentation asks
  only for an inbound rule on the target (FR-012) and says nothing about outbound rules for the
  bastion's endpoint (research R5). The first real session, in the server brief's proof, settles
  it. If it fails, the fix is an outbound-only rule inside the network (TCP 22 to the network's
  range) on the bastion's subnet, never an inbound rule from the internet; the default security
  list stays empty.
- **Someone changes the default route table or DHCP options by hand**: both are under code, so the
  next plan shows the change and the drift check fails.
- **Invalid IPv6**: the network is IPv4 only; no IPv6 range is assigned, so `::/0` cannot apply,
  and tests still assert no rule uses it.

## Requirements *(mandatory)*

### Functional Requirements

**Network module (reused by uat and dev)**

- **FR-001**: A single network module MUST create a private network with the range, environment
  name and subnets given as inputs, and MUST be usable by prod, uat and dev without code changes;
  environment differences are inputs only.
- **FR-002**: The module MUST NOT create an internet gateway, and every subnet it creates MUST
  forbid public addresses on anything placed in it.
- **FR-003**: The prod stack MUST call the module with network 10.10.0.0/16, app subnet
  10.10.1.0/24 and data subnet 10.10.2.0/24.
- **FR-004**: Each subnet's route table MUST send all internet-bound traffic to the network's NAT
  gateway and all traffic for the region's Oracle services to its service gateway, and MUST have no
  other route.
- **FR-005**: The module MUST create one NAT gateway and one service gateway per network. Prod's NAT
  gateway is the region's only one under the current limit. How uat and dev reach the internet is
  decided in their own briefs, and this brief MUST NOT add a switch or a second path for it
  (constitution XI). No network is peered or attached to another.
- **FR-006**: The module MUST take over the network's default security list in the same apply that
  creates the network, and leave it with no ingress and no egress rules. It MUST also take over the
  network's default route table (no routes) and default DHCP options (the network's own resolver,
  as the cloud creates them), so a hand change to any of the three is drift.
- **FR-007**: The module MUST create the security group `internal`, allowing all protocols inbound
  from its own members only, and allowing outbound traffic so members can use the NAT and service
  gateways.
- **FR-008**: The module MUST create an empty security group `db-client` (members are assigned to
  `app` and `workers` by the server brief) and a security group `mysql` that allows inbound TCP 3306
  only from `db-client`, and nothing else.
- **FR-009**: No security list or security group created by the module MAY have an inbound rule
  whose source is the internet (`0.0.0.0/0`, `::/0`) or any range outside the network. The only
  SSH rule allowed is from the bastion's address inside the network (FR-011).
- **FR-010**: Every range input (network, subnets) MUST be validated: a valid IPv4 block; within
  the private ranges; subnets inside the network; subnets not overlapping; network and subnet
  prefix sizes within agreed bounds. An invalid value MUST fail the plan with a message naming the
  input.

**Break-glass bastion**

- **FR-011**: The network module MUST create one bastion per network (so prod now, and uat and dev
  later, get the same break-glass path), targeting one of the network's subnets, with a maximum
  session length of 3 hours and a client allow-list holding one placeholder address that nobody uses (a
  documentation-only range), and MUST define no
  bastion session. Sessions opened by hand are not managed and are not drift. In an incident the
  owner widens the allow-list to their current address by pull request through the normal apply
  pipeline, then narrows it back after the incident in a second pull request.
- **FR-012**: Servers' security MUST allow SSH from the bastion's private address only, so a
  session can work during an incident without any internet-facing rule.

**Tests and checks**

- **FR-013**: Automated tests (plan only, no cloud access) MUST cover the module and the prod stack
  and assert: no internet gateway; no subnet allows public addresses; no inbound rule from outside
  the network in any security list or group; the default security list is empty; `mysql` admits
  only `db-client` on 3306; routes go only to the NAT and service gateways; no peering or routing
  gateway exists; the bastion allow-list holds no internet-wide range; no bastion session is
  defined.
- **FR-014**: Automated tests MUST prove that invalid ranges are rejected: a malformed block, a
  public range, a subnet outside the network, overlapping subnets, and prefixes outside the
  bounds.
- **FR-015**: The tests MUST run in the existing checks on every pull request, and the module MUST
  pass the repository's formatting, validation, lint, security-scan and documentation checks with
  no new high or critical findings.

**Prod stack, drift and operations**

- **FR-016**: The prod stack MUST be its own root with its own state key, wire modules only, and be
  planned on pull requests and applied only through the existing owner-started, count-checked apply
  pipeline.
- **FR-017**: The weekly drift check MUST plan prod as well as global, with read-only credentials,
  using the same single `drift` issue and failure rules as global.
- **FR-018**: Every resource MUST carry the tags `env`, `stack` and `managed_by = "terra"` (and
  `role` where it applies), and names MUST follow `<env>-<kind>` (for example `prod-vcn`,
  `prod-app`, `prod-data`, `prod-nat`, `prod-nsg-internal`), except the bastion, named
  `<env>bastion` (`prodbastion`) because bastion names allow letters and digits only.
- **FR-019**: The module MUST expose as outputs what later briefs need: network id, subnet ids by
  name, security group ids by name, and the bastion id. No secret is output.
- **FR-020**: After the first apply, the network MUST be read back from the cloud and checked
  against FR-002–FR-009, FR-011 and FR-012, and a fresh plan showing no changes recorded in `docs/proofs/`.
- **FR-021**: The pull request MUST cite the recorded constitution exception for the uat test, and
  the runbook MUST describe the drift response for prod and how to open and close a break-glass
  bastion session, including widening and narrowing the allow-list.

### Key Entities

- **Network**: the environment's private address space (prod 10.10.0.0/16); no internet gateway.
- **Subnet**: a private slice of the network (`app`, `data`) that forbids public addresses and has
  its own routes.
- **Gateway**: NAT (outbound internet) and service (Oracle services), one of each per network; no
  inbound path.
- **Default security list**: created by the cloud with the network; taken over and kept empty.
- **Security group**: per-workload rules — `internal` (servers to servers), `mysql` (database
  port from database clients), and `db-client`, the group for `app` and `workers`.
- **Bastion**: the break-glass access service on the prod network; sessions are opened by hand
  only and expire.
- **Drift issue**: the single open issue labelled `drift`, now covering global and prod.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the apply, 0 internet gateways, 0 subnets that allow public addresses and 0
  inbound rules from outside the network exist in the prod network.
- **SC-002**: The default security list holds 0 rules and the default route table 0 routes, after
  the apply and in every weekly check.
- **SC-003**: The database port admits only members of `db-client`; no other source appears in
  any rule. (Which servers join `db-client`, only `app` and `workers`, is proved by the server
  brief.)
- **SC-004**: 100% of the invalid-range cases listed in FR-014 fail the plan; 0 valid cases fail.
- **SC-005**: The plan after the apply reports 0 changes and stays at 0 in every weekly drift check
  with no hand changes; a hand change is reported within 7 days, or at once when run by hand.
- **SC-006**: The bastion exists with 0 sessions defined in code and 0 standing sessions.
- **SC-007**: uat and dev can later use the network module with 0 code changes, inputs only.
- **SC-008**: The feature adds 0 USD to the monthly bill.

## Assumptions

- The everyday plan and apply credentials from spec 001 already manage networks and bastions in the
  prod compartment; no bootstrap change is needed.
- The region's NAT gateway limit stays at 1 for now (owner decision). uat and dev egress is an
  open question for briefs 6 and 9.
- "Talk to each other freely" means all protocols and ports between prod servers, through the
  `internal` group; servers join it in the server brief.
- The database port is 3306 only; the MySQL X protocol (33060) is not used and stays closed.
- Placement of servers in subnets follows the build guide (`app` in the app subnet; `workers` and
  the database in the data subnet) and is fixed by the server and database briefs, not here.
- The network is IPv4 only.
- Subnets use their own route tables; the default route table is taken over only so that it stays
  empty and unused.
- Port-forwarding bastion sessions are the break-glass default: they need no agent plugin on the
  server. Managed SSH sessions need Oracle's agent Bastion plugin, which is the server brief's
  concern.
- The bastion's maximum session length is 3 hours, the same window as a uat run.
- Prefix bounds for validation: network /16 to /24, subnets /24 to /28; the private ranges are
  10.0.0.0/8, 172.16.0.0/12 and 192.168.0.0/16.
- The recorded constitution exception "VI: uat test for server-level changes" covers this brief
  and the next (the prod server); it is already in the constitution's Active Exceptions and ends
  when the uat stack and its workflow are merged.
- Out of scope: servers, tunnels and DNS (brief 5), the database (brief 7), alarms for servers and
  the database (with those briefs). This brief creates no resource that needs an alarm: the
  network, gateways, security rules and bastion have no failure mode to watch while nothing runs,
  and drift is covered by the weekly check.
