# Feature Specification: Login Addresses — the public sign-in address and the owner-only administration address

**Feature Branch**: `014-auth-addresses`

**Created**: 2026-12-15

**Status**: Draft

## Clarifications

### Session 2026-12-15

- Q: What proves that sign-in works? → A: The login service's health page, which checks its own
  database; the monitor expects the page's agreed text (path and text in the contract).

**Input**: User description: "Provide the two addresses our shared login service needs. The public
one, at our "auth" name, reaches the app server through its tunnel so that users of every product
can sign in. The second is for the login service's administration pages; it reaches the same server,
but only the owner can open it, after passing our access login. The "auth" name is already free,
because the old record that used it has been removed. The public address gets an outside uptime
monitor that fails when sign-in is not working, not just when the server is off. Monitors can be
switched on one address at a time, so an address that is not serving yet raises no alarm and does
not hold back the others. Done means: the public address reaches the app server; the administration
address asks for our access login and refuses anyone else; no other name in the domain changes; and
the monitor stays silent until it is switched on, then alerts on a failure. The login service itself
is not part of this. The cost is zero."

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `prod` (two new routes on the `app` server's existing tunnel, the Access application for the administration address, the outside monitor of the public address, one switch per site monitor). `global` only accepts the two new names as prod's. `bootstrap`, `uat` and `dev` are unchanged. |
| Resources added | In prod: route and DNS name `auth.appliedintelligent.com` (public) and `auth-admin.appliedintelligent.com` (owner only, behind Access) on the `app` tunnel; one Access application for `auth-admin` using the existing owner policy; one outside uptime monitor of the public address, created switched off; a `docs/runbook.md` entry for its alert; a contract for the login service's operators (`docs/pons/auth-addresses.md`). |
| Resources changed | In prod, the outside site monitors' single shared switch becomes one switch per address. The existing monitors of `appliedintelligent.com` and `staging.appliedintelligent.com` keep their state, settings and identity: the plan shows no change to them. In global, the list of names owned elsewhere gains `auth` and `auth-admin`. Nothing else. |
| Monthly cost | 0 USD. Tunnel routes, DNS records and Access applications for a single user are within Cloudflare's free plans; the outside-monitoring free plan includes 10 monitors, 2 are in use, this adds 1. |
| uat test required | No. No server, image, boot step, server module or network rule changes; the routes are tunnel configuration held at Cloudflare, served by the `cloudflared` already running on `app`. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Users of every product reach sign-in at the public address (Priority: P1)

The shared login service runs on the `app` server (built by pons and fabrica, not here). Every
product sends its users to `https://auth.appliedintelligent.com` to sign in. terra provides that
address: a public name that reaches the `app` server through its existing tunnel, open to anyone on
the internet, with no Access login in front of it (the login service is itself the login).

**Why this priority**: Without the address no product can sign anyone in; it is the reason for the
feature.

**Independent Test**: Plan global and prod and confirm they add only the `auth` name and its route.
After the applies, request the public address from outside and confirm the request reaches the `app`
server (any answer from the server's own web front, even "nothing here yet", counts; a Cloudflare
error that the origin is unreachable does not).

**Acceptance Scenarios**:

1. **Given** the applies, **When** anyone on the internet opens `https://auth.appliedintelligent.com`,
   **Then** the request reaches the `app` server through its tunnel, without an Access login.
2. **Given** the applies, **When** the address is opened over plain HTTP, **Then** it is redirected to
   HTTPS (the zone's existing always-HTTPS setting).
3. **Given** the `app` server, **When** its network rules are inspected, **Then** nothing has
   changed: there is still no inbound rule from the internet.

---

### User Story 2 - Only the owner reaches the administration pages (Priority: P1)

The login service's administration pages control every account of every product. They get their own
address, `https://auth-admin.appliedintelligent.com`, which reaches the same `app` server but only
after our Access login, and only for the owner. Anyone else is refused before any request reaches the
server. CI has no business there and is refused too.

**Why this priority**: An exposed administration page of the login service is a takeover of every
product at once; it must be closed from the first apply.

**Independent Test**: After the apply, open the administration address in a fresh browser and confirm
the Access login appears; pass it as the owner and confirm the request reaches the `app` server; try
with another email address and with the CI service token and confirm both are refused.

**Acceptance Scenarios**:

1. **Given** the apply, **When** anyone opens `https://auth-admin.appliedintelligent.com` without an
   Access session, **Then** they get the Access login page and no request reaches the server.
2. **Given** the owner passes the Access login, **When** they open the address, **Then** the request
   reaches the `app` server.
3. **Given** any other email address, **When** it attempts the Access login, **Then** it is refused.
4. **Given** the production CI service token, **When** it is presented to the address, **Then** it is
   refused.
5. **Given** the administration pages, **When** someone tries them through the public address
   instead, **Then** terra does not prevent it; keeping them off the public address is the login
   service's job, stated in the contract (see Edge Cases).

---

### User Story 3 - The owner learns when sign-in stops working (Priority: P1)

The public address gets an outside uptime monitor that checks the login service itself, not just
that something answers: it fails when the server is off, when the tunnel is down, and also when the
server answers but sign-in cannot work. It emails the owner on failure and names a runbook entry.

**Why this priority**: When sign-in fails every product fails with it; a check that only proves the
server is on would stay green while nobody can log in.

**Independent Test**: In a plan-only test, confirm the monitor of the public address checks the
agreed sign-in condition rather than mere reachability. After switch-on, stop the login service
while the server stays up and confirm the owner is emailed; start it again and confirm the alert
resolves.

**Acceptance Scenarios**:

1. **Given** the apply, **When** the public address's monitor is read back, **Then** it checks
   the login service's own health page on the public address (one that checks the service's database)
   and expects that page's agreed text, from outside, every 3 minutes like the other site monitors.
2. **Given** the monitor is switched on, **When** the server is off or the tunnel is down, **Then**
   the owner is emailed.
3. **Given** the monitor is switched on, **When** the server answers but the login service is down or
   cannot sign anyone in, **Then** the owner is emailed.
4. **Given** an alert, **When** sign-in works again, **Then** the alert resolves without any change in
   terra.
5. **Given** the monitor, **When** its name is read, **Then** it carries its severity (CRITICAL), its
   runbook entry, and the tag marker (`managed_by=terra`, `env=prod`, `stack=prod`, `role=app`).

---

### User Story 4 - Each address's monitor is switched on by itself (Priority: P1)

The login service, the main site and staging will start serving at different times. Each address's
outside monitor is created switched off and has its own switch, so the owner turns on a monitor only
when its own address serves, through a small reviewed change, without waiting for the others and
without false alarms from the ones still empty.

**Why this priority**: One shared switch forces a choice between waiting for the slowest service and
accepting alarms that teach the owner to ignore them.

**Independent Test**: In a plan-only test, switch on the `auth` monitor alone and confirm the plan
changes only that monitor, in place. Confirm a misspelt address in the switches fails the plan.
Confirm the existing monitors of the apex and staging are unchanged by this feature's plan.

**Acceptance Scenarios**:

1. **Given** the first apply, **When** it finishes, **Then** the new monitor is switched off and the
   existing monitors are exactly as they were.
2. **Given** a switched-off monitor, **When** its address fails for any length of time, **Then** no
   alert is raised.
3. **Given** all monitors off, **When** one address's switch is turned on, **Then** the plan updates
   only that monitor, in place, and destroys or replaces nothing.
4. **Given** a switch naming an address that has no monitor, **When** the plan runs, **Then** it fails
   and names the unknown address.
5. **Given** a switched-on monitor, **When** someone pauses it by hand on the service, **Then** the
   next prod plan or weekly drift check shows the difference.

---

### User Story 5 - No other name in the domain changes (Priority: P1)

The zone holds names owned by global, prod, uat and dev. This feature adds exactly two names and
touches no other record, no zone setting and no other stack's names.

**Why this priority**: A login change that disturbs mail records, the apex or another environment's
names would break things unrelated to sign-in.

**Independent Test**: Read the global and prod plans and confirm the only DNS changes are the two
new names; after the applies, list the zone and compare it with the list before.

**Acceptance Scenarios**:

1. **Given** the global plan, **When** it is read, **Then** it changes no record and no setting; it
   only accepts the two names as prod's.
2. **Given** the prod plan, **When** it is read, **Then** the only DNS records it adds are `auth` and
   `auth-admin`, each pointing at the `app` tunnel, and it changes or removes no other record.
3. **Given** the applies, **When** the zone is listed, **Then** it equals the list before plus the two
   names.
4. **Given** a record at `auth` or `auth-admin` created by hand, or pointing anywhere but prod's
   tunnel, **When** the global plan or drift check runs, **Then** it fails as for any other name.

---

### User Story 6 - Tests prove the settings without touching the outside services (Priority: P2)

Plan-only tests with mocked providers prove that `auth` is public, that `auth-admin` is behind the
owner-only policy, that the new monitor checks the sign-in condition, that each monitor is off unless
its own switch is on, and that a misspelt switch fails.

**Why this priority**: The access rule on the administration address is the security of the feature;
a test that fails if someone loosens it catches the mistake before review.

**Independent Test**: Run the repository's test script and confirm the new tests pass without cloud
credentials, and fail when a guarded setting is changed.

**Acceptance Scenarios**:

1. **Given** the tests, **When** they run, **Then** they need no cloud credentials and pass.
2. **Given** `auth-admin` changed to public or to people-and-CI, **When** the tests run, **Then** they
   fail.
3. **Given** the `auth` monitor changed to a plain reachability check, or a switch defaulting to on,
   **When** the tests run, **Then** they fail.

---

### Edge Cases

- **The login service is not deployed yet.** The addresses exist and reach the server's web front,
  which answers whatever it answers for an unknown name; the `auth` monitor stays switched off until
  the login service's brief turns it on.
- **Administration pages reachable on the public address.** Many login services serve their admin
  pages under the same host. terra only adds the protected address; the contract requires the login
  service to refuse its administration pages on `auth.appliedintelligent.com` (or require its own
  admin login there). Access cannot protect a path on a public name without blocking sign-in.
- **The owner's Access session expires** while on the admin pages: they are sent back through the
  Access login; nothing in terra changes.
- **The `app` server is replaced** (runbook `server-replace`). The tunnel and its routes belong to the
  server's entry, not the instance; both addresses work again once the new instance's `cloudflared`
  connects.
- **Health page path or text changes** in a new login service release: the monitor fails until its
  settings follow in a terra change; the contract says such a change is linked work.
- **Switched on before the service serves.** The monitor alerts within one check interval; the
  runbook says to confirm the condition passes by hand before switching on.
- **Staging sign-in.** There is no staging address for the login service in this feature; staging
  products sign in through the same public address or a later brief adds one (see Assumptions).
- **uat and dev.** They get no login addresses here; a uat run tests servers, not the login service.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The prod stack MUST route `auth.appliedintelligent.com` to the `app` server through
  its existing tunnel, open to the public with no Access application in front of it.
- **FR-002**: The prod stack MUST route `auth-admin.appliedintelligent.com` to the same `app` server
  through the same tunnel, behind an Access application that allows only the owner's email through
  the existing owner-only (`people`) policy, and refuses everyone else, the CI service token included.
- **FR-003**: Both routes MUST be declared in the `app` entry of prod's servers list, like the
  existing routes, so the DNS names, tunnel ingress and Access application derive from it.
- **FR-004**: Both routes MUST target the `app` server's local web front (the same local service as
  the existing sites), which pons configures to dispatch by name to the login service.
- **FR-005**: The global stack MUST accept `auth` and `auth-admin` as names owned by prod and MUST NOT
  change any record, zone setting or other accepted name.
- **FR-006**: The public address MUST get an outside uptime monitor that fails when sign-in cannot
  work, not only when nothing answers: it MUST request the login service's health page on the public
  address, a page that answers successfully only when the service and its database work, and MUST
  fail unless the answer is a success that contains the agreed text. The page's path and text are
  settings of the monitor, stated in the contract (FR-012); terra does not build the page.
- **FR-007**: The administration address MUST NOT get an outside uptime monitor (Access answers for
  it, so a monitor would test Access, not the service).
- **FR-008**: Every outside site monitor MUST have its own switch, keyed by its address, defaulting
  to off. A switch naming an address that has no monitor MUST fail the plan with the address named.
- **FR-009**: Replacing the shared switch MUST NOT destroy, replace or change the state of the
  existing monitors of `appliedintelligent.com` and `staging.appliedintelligent.com`.
- **FR-010**: The new monitor MUST be created switched off and MUST email the owner on failure once
  switched on; its name MUST carry its severity (CRITICAL), its runbook entry and the tag marker.
- **FR-011**: `docs/runbook.md` MUST gain an entry for the sign-in monitor (what failing means, first
  checks, switching on), and the `site-down` entry MUST describe the per-address switch.
- **FR-012**: The feature MUST ship a contract for the login service's operators
  (`docs/pons/auth-addresses.md`): both addresses, the local service they reach, the condition the
  monitor checks (the health page's path, the text it must contain, and that it must fail when the
  service or its database cannot sign anyone in), that admin pages must not be usable on the public
  address, and the one-line switch-on change.
- **FR-013**: Plan-only tests MUST guard FR-001, FR-002, FR-006, FR-008 and FR-009 and run without
  cloud credentials.
- **FR-014**: The change MUST add no monthly cost and no inbound internet rule, public IP or server
  change.
- **FR-015**: The changes MUST ship as separate PRs per stack, global before prod, and the real-world
  checks MUST be recorded in `docs/proofs/0014-auth-addresses.md`.

### Key Entities

- **Login route**: a name in the zone, the `app` server it reaches, the local service, and who may
  pass (`public` for `auth`, `people` for `auth-admin`).
- **Owner-only Access application**: the gate on `auth-admin`; uses the existing owner policy.
- **Site monitor**: one per public address; checked condition, interval, severity, runbook entry, tag
  marker, and its own on/off switch.
- **Monitor switches**: a map from public address to on/off, validated against the monitored
  addresses.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From outside, `https://auth.appliedintelligent.com` reaches the `app` server in 10 out
  of 10 requests, with no login in front of it.
- **SC-002**: `https://auth-admin.appliedintelligent.com` shows the Access login to 100% of requests
  without a session; the owner gets through; another email and the CI token are refused in 100% of
  attempts.
- **SC-003**: The zone after the applies equals the zone before plus exactly two names; zero other
  records or settings change.
- **SC-004**: With the monitor switched off, zero alerts reach the owner while the address fails.
- **SC-005**: With the monitor switched on, a sign-in failure emails the owner within 10 minutes.
- **SC-006**: Switching on one address's monitor changes exactly one monitor in the plan; the existing
  two monitors show zero changes in this feature's plan.
- **SC-007**: The monthly bill stays 0 USD; the outside-monitoring account uses 3 of its 10 free
  monitors.

## Assumptions

- The administration address is named `auth-admin` (it is free; the old `admin` name was removed in
  #72 and is not reused, to keep the pair visibly together). It can be changed in clarification.
- "Only the owner" means the owner's email through the existing `people` Access policy, as for
  `grafana` and `ssh-*` for people; no second person is added.
- The `app` server's web front (Caddy, port 80 locally) dispatches by name, as for the apex and
  staging, so both routes target it; the login service's own port is pons's concern.
- One login service serves production and staging products alike; a separate staging login address
  is out of scope.
- The `auth` monitor uses the same interval (3 minutes) and email recipients as the existing site
  monitors; the outside-monitoring free plan allows a check that expects a piece of text on the page.
- The login service offers, or its operators add, a health page that checks its database (decided
  2026-12-15, Question 1 option A). Until it exists the `auth` monitor stays switched off.
- The login service, its database, its configuration and its secrets are pons's and fabrica's; terra
  holds none of them (constitution: terra stops at the OS boundary).
- The existing shared switch's current value (whatever the owner's settings hold) carries over to the
  apex and staging switches, so their monitors do not change.
