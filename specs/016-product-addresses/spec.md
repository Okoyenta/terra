# Feature Specification: Product Addresses — API and web app addresses for each product, production and staging

**Feature Branch**: `016-product-addresses`

**Created**: 2026-12-15

**Status**: Draft

## Clarifications

### Session 2026-12-15

- Q: What is the address pattern for a product `<p>`? → A: Web app `<p>.appliedintelligent.com`
  (production) and `<p>-staging` (staging); API `<p>-api` (production) and `<p>-api-staging`
  (staging). Pages projects are named `<p>` and `<p>-staging`.
- Q: What is the first product's name? → A: The owner left it open ("go with anything"): `lumen`,
  a working name in the repository's Latin style (terra, pons, fabrica). It may change freely until
  the first apply; after that a rename is a retire plus add (FR-006).
- Q: Constitution X asks for a monitor on every new public hostname; which product addresses get
  one? → A: The production API only. Exception recorded in this spec: a product's staging addresses
  (not customer-facing) and its web app addresses (served by Cloudflare Pages, not by our servers)
  get no outside monitor. One monitor per product.

**Input**: User description: "Give our first product its internet addresses in a way that makes the
next product a small, reviewed change. Each product gets a public address for its API in production
and another for staging, both reaching our app server through its existing tunnel, and an address for
its web app in production and another for staging, both served by our static site host from separate
projects. Each production API gets an outside monitor that checks whether the API is healthy, and that
can be switched on for one product at a time once it is live. The total number of monitors must stay
within the free plan, with the limit stated for future products. A web app project cannot be deleted
by accident. Done means: both API addresses reach the app server; a test page published to each web
app project appears at its own address and not at the other; the monitor is silent until switched on
and then alerts on failure; no other address changes; and a trial plan shows that adding a second
product takes only one new entry. The API, the web app's content, the company site and the blogs are
not part of this. The cost is zero."

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `global` (the products list, one Pages project per product per environment with its custom domain and DNS record, and acceptance of the API names as prod's). `prod` (the API routes on the `app` server's existing tunnel and one outside monitor per production API, both derived from global's products list). `bootstrap`, `uat` and `dev` are unchanged (the everyday credentials already manage Pages, records and monitors; the site-deploy token exists since spec 001). |
| Resources added | Per product, from one entry: 2 Pages projects (production and staging web app) with their custom domains and proxied DNS records in global; 2 routes and DNS names on the `app` tunnel (production and staging API) in prod; 1 outside monitor of the production API, created switched off. For the first product, `lumen`: `lumen`, `lumen-staging`, `lumen-api`, `lumen-api-staging` (projects `lumen` and `lumen-staging`). Also a `docs/runbook.md` entry for the API monitor, and a contract for fabrica and pons. |
| Resources changed | In global, the list of names owned elsewhere gains the two API names, derived from the products list. Nothing else: no existing record, zone setting, route, Access application or monitor changes. |
| Monthly cost | 0 USD. Pages is free for unlimited projects, requests and bandwidth (Direct Upload deploys use no builds); tunnel routes and proxied records are free; the outside-monitoring free plan includes 10 monitors, 3 are in use. This adds 1 (the production API, switched off): 4 of 10. One monitor per product; with 3 reserved for the company site and blogs, the plan holds 4 products, 7 without that reservation. |
| uat test required | No. No server, image, boot step, server module or network rule changes; the routes are tunnel configuration held at Cloudflare, served by the `cloudflared` already running on `app`. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The product's API answers at its production and staging addresses (Priority: P1)

The product's API runs on the `app` server in two Compose projects, production and staging (built by
fabrica, deployed by pons, not here). terra gives each its public address, both reaching the `app`
server through its existing tunnel, open to the internet with no Access login in front (the API does
its own authentication through the shared login service).

**Why this priority**: Without the addresses the product's web app and mobile clients have nothing to
call; it is the reason for the feature.

**Independent Test**: Plan global and prod and confirm they add only the two API names and their
routes. After the applies, request both addresses from outside and confirm each request reaches the
`app` server (any answer from the server's own web front counts; a Cloudflare error that the origin is
unreachable does not).

**Acceptance Scenarios**:

1. **Given** the applies, **When** anyone on the internet opens the production API address, **Then**
   the request reaches the `app` server through its tunnel, without an Access login.
2. **Given** the applies, **When** anyone opens the staging API address, **Then** the request reaches
   the same `app` server through the same tunnel, without an Access login.
3. **Given** either address, **When** it is opened over plain HTTP, **Then** it is redirected to HTTPS
   (the zone's existing always-HTTPS setting).
4. **Given** the `app` server, **When** its network rules are inspected, **Then** nothing has changed:
   there is still no inbound rule from the internet.

---

### User Story 2 - The web app is served from its own project at each address (Priority: P1)

The product's web app is static files served by the static site host, not by the prod servers.
Production and staging are separate projects, each with its own custom domain, so a staging deploy can
never reach production users. fabrica's CI deploys to them with the existing site-deploy token; nobody
connects a repository in the dashboard.

**Why this priority**: Users reach the product through the web app; production and staging must not
leak into each other.

**Independent Test**: After the apply, publish a test page with a distinct marker to the production
project and another to the staging project; confirm each marker appears at its own address and not at
the other's.

**Acceptance Scenarios**:

1. **Given** the apply, **When** the projects are listed, **Then** the product has exactly two web app
   projects, production and staging, each with its custom domain attached and active.
2. **Given** a test page published to the production project, **When** both web app addresses are
   opened, **Then** it appears at the production address and not at the staging address.
3. **Given** a test page published to the staging project, **When** both addresses are opened,
   **Then** it appears at the staging address and not at the production address.
4. **Given** either address, **When** it is opened over plain HTTP, **Then** it is redirected to HTTPS
   with TLS 1.2 or later.
5. **Given** a project, **When** its settings are read back, **Then** it has no connection to a source
   repository (deploys come only by upload from fabrica's CI).

---

### User Story 3 - A web app project cannot be deleted by accident (Priority: P1)

A deleted project takes its address down and loses its deploy history. A change that would delete or
replace a web app project is blocked before apply unless the reviewer deliberately allows it.

**Why this priority**: A renamed or removed entry in the products list must not silently delete a live
web app.

**Independent Test**: On a scratch branch, remove or rename the product's entry and confirm the PR's
plan fails with the deletion named; add the deliberate-destroy label and confirm it passes with a
warning.

**Acceptance Scenarios**:

1. **Given** a plan that destroys or replaces a web app project, **When** the PR has no
   `allow-destroy` label, **Then** the plan check fails and names the project.
2. **Given** the same plan with the `allow-destroy` label, **When** it runs, **Then** it passes with a
   warning, and the apply still needs the owner's approval.
3. **Given** a project deleted by hand outside terra, **When** the next global plan or weekly drift
   check runs, **Then** it shows the project missing.

---

### User Story 4 - The owner learns when a live production API is unhealthy (Priority: P1)

Each production API gets an outside uptime monitor that checks the API's own health page, not just
that something answers. It is created switched off, has its own switch, and once switched on emails
the owner on failure and names a runbook entry.

**Why this priority**: An API that is down breaks the product for every user; an alarm on an API that
is not deployed yet would teach the owner to ignore alarms.

**Independent Test**: In a plan-only test, confirm the monitor checks the agreed health condition and
is off by default. After the apply, confirm the monitor is paused and raises nothing while the API is
not serving; switch it on in a reviewed change, stop the API while the server stays up, confirm the
owner is emailed, start it again and confirm the alert resolves.

**Acceptance Scenarios**:

1. **Given** the first apply, **When** the monitor is read back, **Then** it is switched off and checks
   the production API's health page from outside every 3 minutes, like the other site monitors.
2. **Given** the switched-off monitor, **When** the API fails for any length of time, **Then** no alert
   is raised.
3. **Given** the product's switch turned on, **When** the plan runs, **Then** it updates only that
   monitor, in place, and destroys or replaces nothing.
4. **Given** the monitor switched on, **When** the server is off, the tunnel is down, or the server
   answers but the API's health page does not show success, **Then** the owner is emailed.
5. **Given** a switch naming a product or address that has no monitor, **When** the plan runs,
   **Then** it fails and names it.
6. **Given** the monitor, **When** its name is read, **Then** it carries its severity, its runbook
   entry and the tag marker (`managed_by=terra`, `env=prod`, `stack=prod`, `role=app`).

---

### User Story 5 - Adding the next product is one reviewed entry (Priority: P1)

Every address, project, route and monitor of a product derives from one entry in a products list. The
next product is a PR that adds one entry; its plans show only that product's new resources, and a check
refuses an entry that would take the monitor count past the free plan.

**Why this priority**: The company expects several products; copying blocks of configuration per
product invites inconsistent addresses, forgotten monitors and missing guards.

**Independent Test**: On a scratch branch, add a second, made-up product entry and plan both stacks;
confirm the only changes are that product's projects, records, routes and monitor, and that no other
file changes. Then add entries until the monitor limit is passed and confirm the plan fails, stating
the limit.

**Acceptance Scenarios**:

1. **Given** a second product entry, **When** global and prod are planned, **Then** they add exactly
   that product's two projects with their domains and records, its two API routes and names, and its
   one switched-off monitor, and change nothing else.
2. **Given** an entry whose addresses clash with an existing name in the zone, **When** the plan runs,
   **Then** it fails and names the clash.
3. **Given** entries that would take the outside monitors past the free plan's limit, **When** the
   plan runs, **Then** it fails and states the limit and the count.
4. **Given** an entry with an invalid product name, **When** the plan runs, **Then** it fails with the
   naming rule.

---

### User Story 6 - No other address changes (Priority: P1)

The zone holds names owned by global, prod, uat and dev. This feature adds exactly the first product's
four names and touches no other record, zone setting, route, Access application or monitor.

**Why this priority**: An address change for one product that disturbs sign-in, mail, the apex or
another environment breaks things unrelated to the product.

**Independent Test**: Read the global and prod plans and confirm the only DNS changes are the four new
names; after the applies, list the zone and compare it with the list before.

**Acceptance Scenarios**:

1. **Given** the plans, **When** they are read, **Then** the only records added are the first
   product's four names, and no other record, setting, route, Access application or monitor changes.
2. **Given** the applies, **When** the zone is listed, **Then** it equals the list before plus the four
   names.
3. **Given** a record at one of the product's names created by hand, **When** the global plan or drift
   check runs, **Then** it fails as for any other name.

---

### User Story 7 - Tests prove the settings without touching the outside services (Priority: P2)

Plan-only tests with mocked providers prove that one entry produces the full set (two projects with
domains and records, two public routes, one monitor), that the monitor checks the health condition and
is off by default, that a misspelt switch, a name clash, an invalid name and a monitor count past the
limit each fail, and that API addresses are public while no project has a source connection.

**Why this priority**: These rules will be applied by every future product entry; a careless edit must
fail before review.

**Independent Test**: Run the repository's test script and confirm the new tests pass without cloud
credentials, and fail when a guarded setting is changed.

**Acceptance Scenarios**:

1. **Given** the tests, **When** they run, **Then** they need no cloud credentials and pass.
2. **Given** the monitor switched on by default or changed to a plain reachability check, **When** the
   tests run, **Then** they fail.
3. **Given** the monitor limit raised past the free plan without changing the stated plan, or the
   count check removed, **When** the tests run, **Then** they fail.

---

### Edge Cases

- **The API is not deployed yet.** Both API addresses reach the server's web front, which answers
  whatever it answers for an unknown name; the monitor stays switched off until a reviewed change turns
  it on after the health page is proved by hand.
- **Nothing published to a web app project yet.** The custom domain answers the host's default "nothing
  here" page; no alert is raised.
- **The host's own default address.** Each project is also reachable at the host's own
  `<project>.pages.dev` name, and upload deploys on a non-production branch get preview addresses. These
  are the host's, not in the zone; the contract tells fabrica to deploy only to the production branch
  and to treat staging builds as public.
- **Site-deploy token can delete projects.** The token fabrica holds is account-wide for Pages (spec
  008, accepted gap); "by accident" here means through terra changes. A project deleted with the token
  shows as missing in the next plan or drift check and is recreated by apply; its deploy history is lost.
- **Health page path or text changes** in a new API release: the monitor fails until its settings
  follow in a terra change; the contract says such a change is linked work.
- **Switched on before the API serves.** The monitor alerts within one check interval; the runbook says
  to confirm the condition passes by hand before switching on.
- **A product is retired.** Removing its entry destroys its projects, which the deletion guard blocks
  until the PR carries the `allow-destroy` label with the reason and rollback path; its routes, records
  and monitor go with it.
- **The `app` server is replaced** (runbook `server-replace`). The routes belong to the server's
  entry, not the instance; both API addresses work again once the new instance's `cloudflared`
  connects.
- **Product name ending in `-api` or `-staging`** would make its names collide with another
  product's (for example a product `x-api` and the API of `x`): the naming rule refuses those endings.
- **Address name collides** with a reserved or existing name (`auth`, `staging`, `www`, `blog`, `ssh-*`,
  `grafana`, `code`, `vscode`, mail names): the plan fails (US5 scenario 2).
- **uat and dev.** They get no product addresses here.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: terra MUST hold one products list; each entry (a product name plus optional health-check
  settings) MUST be the only input needed to create all of that product's addresses, projects, routes
  and monitors.
- **FR-002**: For each product, the prod stack MUST route a production API address and a staging API
  address to the `app` server's local web front through its existing tunnel, public, with no Access
  application in front of them; pons's web front dispatches by name to the right Compose project.
- **FR-003**: For each product, the global stack MUST create two static site projects, production and
  staging, each upload-only (no source repository connection), each with its custom domain attached and
  its proxied DNS record in the zone.
- **FR-004**: Addresses MUST follow one fixed scheme derived from the product name `<p>`: web app
  `<p>` (production) and `<p>-staging` (staging), API `<p>-api` (production) and `<p>-api-staging`
  (staging); the projects are named `<p>` and `<p>-staging`. Each address MUST be a single label under
  `appliedintelligent.com`, so the zone's free certificate covers it.
- **FR-005**: The global stack MUST accept each product's API names as prod's, derived from the
  products list, and MUST NOT change any other record, zone setting or accepted name.
- **FR-006**: A plan that destroys or replaces a web app project MUST fail unless the PR carries the
  `allow-destroy` label (the existing guard covers these projects).
- **FR-007**: Each production API MUST get an outside uptime monitor that requests the API's health
  page on the production API address and fails unless the answer is a success containing the agreed
  text; path and text are settings of the product's entry with defaults stated in the contract; terra
  does not build the page.
- **FR-008**: Each monitor MUST be created switched off, with its own switch per product defaulting to
  off; a switch naming a product without a monitor MUST fail the plan with the name. Switching one on
  MUST change only that monitor, in place.
- **FR-009**: Once switched on, a monitor MUST email the owner on failure; its name MUST carry its
  severity, its runbook entry and the tag marker.
- **FR-010**: The plan MUST fail when the outside monitors (existing plus product monitors) would exceed
  the free plan's limit, stating the limit and the count. The free plan's 10 monitors, the 3 in use, the
  monitors per product and the resulting number of products the plan can hold MUST be stated beside the
  products list and in the runbook: 1 monitor per product, 3 reserved for the company site and blogs
  (spec 008 PR 2b), so 4 products today.
- **FR-017**: A product's staging API, production web app and staging web app addresses MUST NOT get
  an outside monitor. This is a recorded exception to constitution X (decided 2026-12-15): staging is
  not customer-facing, and the web apps are served by Cloudflare Pages, not by servers terra runs. The
  exception MUST be written beside the products list and in the plan's Constitution Check.
- **FR-011**: The feature MUST add no Access application, inbound internet rule, public IP or server
  change, and no other record, route or monitor.
- **FR-012**: `docs/runbook.md` MUST gain an entry for the product API monitor (what failing means,
  first checks, switching on) and one for adding a product.
- **FR-013**: The feature MUST ship a contract for fabrica and pons: the four addresses per product,
  the projects and how to deploy to them, the local service the API addresses reach and the names pons
  must dispatch, the health page condition, and the one-line switch-on change.
- **FR-014**: Plan-only tests MUST guard FR-001 to FR-010 and run without cloud credentials.
- **FR-015**: The changes MUST ship as separate PRs per stack, global before prod; a trial plan with a
  second, made-up product (not merged) MUST be recorded; the real-world checks MUST be recorded in
  `docs/proofs/0016-product-addresses.md`.
- **FR-016**: The change MUST add no monthly cost.

### Key Entities

- **Product entry**: product name; optional health-check path and expected text; the only place a
  product is added.
- **Product address**: one of four names per product (API production, API staging, web app production,
  web app staging), derived from the product name; what serves it (the `app` tunnel or a project).
- **Web app project**: one per product per environment; upload-only; custom domain; protected by the
  deletion guard.
- **API monitor**: one per production API; health condition, interval, severity, runbook entry, tag
  marker and its own switch.
- **Monitor budget**: the free plan's limit, the monitors in use and the monitors each product adds.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From outside, each of the two API addresses reaches the `app` server in 10 out of 10
  requests, with no login in front of it.
- **SC-002**: A test page published to each web app project appears at its own address and at neither
  other web app address in 100% of checks.
- **SC-003**: The zone after the applies equals the zone before plus exactly four names; zero other
  records, settings, routes, Access applications or monitors change.
- **SC-004**: With the monitor switched off, zero alerts reach the owner while the API fails; with it
  switched on, an API failure emails the owner within 10 minutes.
- **SC-005**: A trial plan for a second product needs exactly one new entry and no other edit, and adds
  only that product's resources.
- **SC-006**: A plan that removes a web app project fails 100% of the time without the deliberate
  label.
- **SC-007**: The monthly bill stays 0 USD and the monitor count stays within the free 10, with the
  number of further products the plan can hold written down.

## Assumptions

- Product names are short lower-case labels (letters, digits, hyphens) and become part of every
  address and project name; a product is not renamed in place (a rename is a retire plus add).
- The products list lives in global, which owns Pages and the zone; prod reads it through global's
  remote state (the one allowed cross-stack direction), so one entry drives both stacks.
- Both API addresses target the `app` server's web front (Caddy, port 80 locally), as the apex,
  staging and `auth` do; the API's own ports and the split between production and staging Compose
  projects are pons's concern.
- Web app deploys use the existing site-deploy token (bootstrap's `pages_deploy_token`) held by fabrica;
  no new credential is created.
- The staging web app and staging API are public, like `staging.appliedintelligent.com`; restricting
  them is a later decision.
- The API monitor uses the same interval (3 minutes) and recipients as the existing site monitors; its
  severity is CRITICAL (the product is down for all users) and its runbook entry is `api-down`.
- The 3 monitors in use are the apex, staging and `auth` site monitors. The company site and blogs
  (spec 008 PR 2b, not yet built) planned 3 more; the stated limit counts them as reserved.
- The API, its health page, the web app's content, the company site and the blogs are fabrica's, pons's
  or other specs' work (constitution: terra stops at the OS boundary).
