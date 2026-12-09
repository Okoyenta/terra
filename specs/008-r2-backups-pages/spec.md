# Feature Specification: Off-cloud Backups and Sites — R2 backup stores and Pages projects

**Feature Branch**: `008-r2-backups-pages`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Provide off-cloud backup storage on Cloudflare R2, with one store for
prod backups kept 30 days and one for staging kept 7 days, old backups deleted automatically, and
usage kept within the free 10 GB with an alert where Cloudflare supports one. Each store gets its own
access key confined to it. Keys are created in code, never by hand, and delivered to the
configuration tool through the prod secret store. Also provide Cloudflare Pages projects for the
company site and the blogs on their custom domains. The sites are deployed by the application
repository's own CI using a deploy-only credential created in code, with no manual connection in the
Cloudflare dashboard. Every new public site domain gets an outside uptime monitor. Checks after apply
prove each key is confined to its store, that old backups expire, and that a test page deploys to
its domain. The cost is zero within the free limits."

## Clarifications

### Session 2026-12-09

- Q: Which domains do the company site and the blogs use, and how many blogs are there? → A: All
  in the existing zone. The company site is `www.appliedintelligent.com` (replacing the adopted,
  unused `www` A record). There are two blogs: `blog.appliedintelligent.com` and a second
  subdomain of appliedintelligent.com whose label the owner gives before the plan. Projects are
  `site`, `blog-1` and `blog-2`.
- Q: Should prod backups be locked against deletion and overwrite until they expire? → A: Yes,
  prod only. Each prod backup is locked for 30 days, so no key, including the prod backup key,
  can delete or overwrite it first. Staging has no lock. pons gives every backup a unique name.
  Removing a prod backup early means changing the lock rule in code.
- Q: Cloudflare cannot limit a Pages token to deploys or to named projects. Is the account-wide
  Pages token acceptable, and how does it reach fabrica? → A: Accept the account-wide "Pages
  Write" token and record the gap. Delivery stays as in spec 001: the owner copies the sensitive
  bootstrap output into fabrica's CI secrets, at creation and at every rotation, following the
  runbook. The proof shows the token is refused outside Pages.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `global` (the two backup stores and their expiry rules, the weekly usage check, the Pages projects, their custom domains and DNS records, and one outside uptime monitor per site domain). `bootstrap` only if a credential lacks a right this brief needs (for example the everyday Cloudflare token's right to manage R2 buckets or Pages, or a notification right); the two R2 backup keys, their prod vault secrets `pons-r2-backup-prod` / `pons-r2-backup-staging`, pons's read access to them, and the site-deploy token already exist (spec 001, FR-018, FR-020). `prod`, `uat` and `dev` are unchanged. |
| Resources added | In global: 2 R2 buckets, `ai-backups-prod` and `ai-backups-staging`; an expiry rule on each (30 days on prod, 7 on staging) and an abandon-unfinished-uploads rule on both; a 30-day lock rule on `ai-backups-prod`; 3 Pages projects (`site`, `blog-1`, `blog-2`); a weekly R2 usage check at 8 GB in the drift run; each project's custom domain and its DNS record in the zone; 3 outside uptime monitors, one per new site domain (5 of the free 10 in total). |
| Resources changed | In global, the adopted `www.appliedintelligent.com` A record (an unused address) is replaced by the company site's record. Nothing in other stacks. |
| Monthly cost | 0 USD. R2 is free up to 10 GB-month stored, 1 million write and 10 million read operations a month, with no charge for data out; Pages is free for unlimited sites, requests and bandwidth (deploys uploaded by CI use no Pages builds); the outside monitors fit the free plan (2 of 10 used today, plus one per site domain). Past 10 GB Cloudflare charges 0.015 USD per GB-month, 0.0185 from 2027-03-15; the 8 GB check catches it first. The OCI budget does not see Cloudflare charges. |
| uat test required | No. No server, image, boot step, server module or network rule changes. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Backups have an off-cloud home, cleaned up automatically (Priority: P1)

pons writes the nightly database dumps and other backups of prod and staging to Cloudflare R2, a
different company from the servers, so losing the Oracle account or region never loses the
backups. The owner gets two private stores, `ai-backups-prod` and `ai-backups-staging`. Backups in
prod are deleted automatically 30 days after they were written, staging's after 7 days, so storage
stays inside the free 10 GB without anyone pruning by hand.

**Why this priority**: MySQL's own automatic backups keep only one day, and staging shares the prod
servers; without off-cloud backups one bad upgrade or account problem loses data for good.

**Independent Test**: Plan the global stack and confirm it adds exactly the two stores and their
rules and changes nothing else. After the apply, read both stores back and confirm they are private,
with the expected expiry rules, and that the outputs give both names and never a key.

**Acceptance Scenarios**:

1. **Given** the global stack, **When** it is applied, **Then** `ai-backups-prod` and
   `ai-backups-staging` exist, both private, with no public access and no public domain.
2. **Given** `ai-backups-prod`, **When** its rules are read back, **Then** one enabled rule deletes
   every object 30 days after it was written, and one abandons uploads left unfinished for 7 days.
3. **Given** `ai-backups-staging`, **When** its rules are read back, **Then** the expiry is 7 days
   and the unfinished-upload rule is the same.
4. **Given** a test backup written on day 0, **When** the expiry has passed (day 31 for prod, day 8
   for staging, allowing for the provider's daily run), **Then** it is gone; a backup younger than
   its expiry is never deleted by the rule.
5. **Given** the stores exist, **When** the plan runs again with no change, **Then** it shows no
   change, and the weekly drift check stays empty.

---

### User Story 2 - Each backup key reaches only its own store (Priority: P1)

The prod backup key works only on `ai-backups-prod`, the staging key only on `ai-backups-staging`.
Neither can reach the other store, any other R2 bucket, or any other Cloudflare product. A staging
backup job, or a leaked staging key, can never read or damage prod's backups.

**Why this priority**: Separate prod and staging data is a constitutional rule (IV), and backups
hold full copies of every database.

**Independent Test**: After the apply, with each key, write, read, list and delete a test file in
its own store, and confirm each is refused on the other store. The keys are read from the vault by a
machine during the proof; no person sees them.

**Acceptance Scenarios**:

1. **Given** the staging key, **When** it tries to list, read, write or delete in `ai-backups-prod`,
   **Then** every attempt is refused; and the same for the prod key in `ai-backups-staging`.
2. **Given** each key, **When** it writes, reads and lists a test file in its own store, **Then** all
   succeed.
3. **Given** either key, **When** it tries to change its store's rules or settings, **Then** it is
   refused; **and** each key's token policy, read back, grants only "Workers R2 Storage Bucket Item
   Write" on its own bucket.
4. **Given** the prod key, **When** it tries to delete or overwrite a prod backup younger than 30
   days, **Then** it is refused by the store's lock. **Given** the staging key, **When** it
   deletes a staging backup in its own store, **Then** that succeeds (staging has no lock).

---

### User Story 3 - Keys reach pons through the prod vault, never by hand (Priority: P1)

The two backup keys are created in code by bootstrap and stored in the prod vault as
`pons-r2-backup-prod` and `pons-r2-backup-staging`, each with the endpoint and its store's name.
pons reads them with its own identity. No person types, copies or reads a key, and neither appears
in outputs, plans, pull-request comments or logs. This replaces the build guide's older note that
R2 keys are made by hand in the dashboard.

**Why this priority**: A key a person handles ends up in a chat, a laptop or a commit.

**Independent Test**: After the apply, confirm both vault secrets exist and name the stores this
brief created; confirm pons can read both and that no server, uat or dev identity can; confirm no
plan, comment, output or log line shows a key.

**Acceptance Scenarios**:

1. **Given** the prod vault, **When** its secrets are listed, **Then** both backup secrets exist and
   each names its own store and the R2 endpoint.
2. **Given** pons's identity, **When** it reads either secret, **Then** it succeeds; **Given** a
   server or a uat or dev identity, **When** it tries, **Then** it is refused.
3. **Given** a key must be rotated (yearly or on suspected exposure), **When** the owner follows the
   runbook, **Then** a new key replaces it in the vault and the old one stops working, without a
   person seeing either.

---

### User Story 4 - The owner is warned before the free 10 GB runs out (Priority: P2)

Thirty nightly prod dumps plus seven staging ones must fit in 10 GB. When stored backups across
the account pass 8 GB, the owner is told, early enough to shorten retention, compress, or record a
decision to pay. Cloudflare charges never reach the OCI budget, so this is the only guard.

**Why this priority**: Passing 10 GB starts a small charge rather than breaking anything, and growth
is slow; but the alert must exist from day one (constitution X).

**Independent Test**: After the apply, run the weekly drift workflow by hand and confirm it reports
total R2 storage and passes; run the check with a 1-byte threshold and confirm it fails naming the
runbook entry. (Cloudflare's usage notification needs a Pro plan and does not cover R2 storage; plan
research R4.)

**Acceptance Scenarios**:

1. **Given** the stores exist, **When** the weekly drift run executes, **Then** it reads total R2
   storage and, above 8 GB, fails and opens an issue naming the runbook entry, severity "warning".
2. **Given** the check fires, **When** the owner opens the runbook, **Then** it says what to do (find
   what grew, shorten retention, compress, or record a decision to pay in an ADR).

---

### User Story 5 - The company site and the blogs live on Pages at their own domains (Priority: P1)

The company site and the blogs are static sites served by Cloudflare Pages, not by the prod servers,
so they stay up and cost nothing regardless of the servers. Each has a Pages project with its custom
domain: `site` on `www.appliedintelligent.com`, `blog-1` on `blog.appliedintelligent.com`, and
`blog-2` on a second subdomain the owner names before the plan. The DNS record for each domain is in
code in the global stack; the adopted `www` A record to an unused address is replaced.

**Why this priority**: The public face of the company must not depend on two free-tier servers, and
fabrica needs the projects to exist before it can deploy.

**Independent Test**: Plan the global stack and confirm one project per site with its domain and DNS
record. After the apply, confirm each project exists, each custom domain is active with a valid
certificate, and HTTPS is enforced.

**Acceptance Scenarios**:

1. **Given** the global stack, **When** it is applied, **Then** one Pages project exists per site,
   each with its production branch and its custom domain attached and active.
2. **Given** each custom domain, **When** it is requested over HTTP, **Then** it redirects to HTTPS
   with TLS 1.2 or later.
3. **Given** a project, **When** its settings are read back, **Then** it has no repository connected
   in the dashboard: deploys arrive only from fabrica's CI.
4. **Given** the projects exist, **When** the plan runs again with no change, **Then** it shows no
   change (the provider has had drift bugs with Pages; the plan's research checks them).

---

### User Story 6 - fabrica's CI deploys the sites with a Pages-only credential (Priority: P1)

fabrica's CI builds each site and uploads it to its Pages project with the site-deploy token that
bootstrap created in code (spec 001). Nobody connects a repository in the Cloudflare dashboard. The
token works on Pages and nothing else in the account. Cloudflare cannot limit it to deploys or to
named projects, so it can also change or delete any Pages project. That gap is accepted and recorded.
The owner copies the token from bootstrap's sensitive output into fabrica's CI secrets at creation
and at every rotation (spec 001 FR-020).

**Why this priority**: A deploy path that needs a dashboard click is the kind of hand change the
constitution forbids (I), and a deploy token is the most exposed credential: it lives in another
repository's CI.

**Independent Test**: After the apply, with the site-deploy token, upload a test page to one project
and confirm it is served on that project's custom domain; confirm the same token is refused on DNS,
R2, tunnels, Access and every other product.

**Acceptance Scenarios**:

1. **Given** the site-deploy token, **When** fabrica's CI uploads a build to a project, **Then** it
   is live on that project's custom domain within minutes.
2. **Given** the same token, **When** it tries to change DNS, R2, tunnels, Access or account
   settings, **Then** every attempt is refused.
3. **Given** the token must be rotated, **When** the owner follows the runbook, **Then** a new token
   reaches fabrica's CI and the old one stops working.

---

### User Story 7 - Every new public site domain has an outside uptime monitor (Priority: P1)

Each new public site domain gets an outside uptime monitor on the free plan of the outside
monitoring service, with a severity and a runbook entry, so the owner learns a site is down from an
email, not from a customer.

**Why this priority**: Constitution X: a new public hostname gets its monitor in the same change.

**Independent Test**: After the apply, list the outside monitors and confirm one per new site
domain, checking it over HTTPS, emailing the owner, and that the total stays within the free plan.

**Acceptance Scenarios**:

1. **Given** the sites, **When** the monitors are listed, **Then** each new site domain has one
   monitor and the plan's total stays within the free 10.
2. **Given** a site has not been deployed yet, **When** its monitor is created, **Then** it starts
   paused (as in spec 004) and the runbook says when to turn it on; once the first deploy is proved,
   it is turned on in code.

---

### User Story 8 - Tests prove the guards without touching the cloud (Priority: P1)

Automated tests on every pull request prove both stores are private, that prod expires at 30 days
and staging at 7, that both abandon unfinished uploads, that each site has its domain, DNS record
and monitor, that no key or token is an output, and that the alert threshold is 8 GB.

**Why this priority**: These settings will be revisited for years; a careless edit that drops the
expiry or makes a store public must fail before it is merged.

**Independent Test**: Run the repository's test command; it passes. On a scratch branch, remove the
expiry, change a retention, make a store public, or drop a site's monitor; each makes a test fail.

**Acceptance Scenarios**:

1. **Given** the global stack and the new modules, **When** the tests run, **Then** they assert each
   guard above, with mocked providers and plans only.
2. **Given** any of those guards is removed, **When** the tests run, **Then** at least one fails
   naming the guard.

---

### Edge Cases

- **Backups stop and everything ages out**: expiry by age deletes the last good backup 30 days after
  backups stop. The guard is pons's backup heartbeat (a failed or missing nightly backup alerts long
  before day 30), stated in the runbook; terra does not keep "the last N" because R2's rules cannot.
- **A leaked backup key**: it can read every backup in its store (each holds full database copies),
  so the runbook's first step is rotation (constitution VII). A leaked prod key cannot delete or
  overwrite prod backups, which are locked for their 30 days (FR-009); a leaked staging key can delete
  staging's. Backups should be encrypted by pons before upload; that is pons's decision.
- **pons reuses a backup's name in prod**: the upload is refused by the lock; pons must name every
  backup uniquely (for example with its date and time). The linked pons change says so.
- **A prod backup must go before day 30** (for example erasure on a customer's request): the lock
  rule is changed in code, through a reviewed PR, then the file is removed by the owner, as the
  runbook describes.
- **A bucket with the same name already exists** (created by hand earlier): the apply fails; the
  owner adopts it with an `import` block (constitution I), and the proof records it.
- **Deleting a store**: a plan that deletes either store is a data-bearing deletion and must be
  agreed beforehand (constitution VI); it is blocked by `allow-destroy`, extended to global's stores
  and projects (plan research R10).
- **R2 storage passes 10 GB**: Cloudflare charges about 0.015 USD per GB-month above it, invisible to
  the OCI budget; the weekly 8 GB check is the only guard.
- **More than 1 million writes a month** (for example a backup tool uploading many small files):
  Cloudflare charges per million; the runbook says how to check; no alert is added until there is a
  measured need.
- **A custom domain fails to activate** (a conflicting record, or the zone's settings): the apply
  succeeds but the domain stays pending; the proof checks it is active, and the runbook says what to
  look at.
- **A site domain is already used** (the apex is prod's app; `www` today points at an unused
  address): the global guard refuses a second record at a name. The adopted `www` A record is
  replaced in this change, and the second blog's label must not clash with an existing record or a
  name in `records_owned_elsewhere`.
- **A later blog on its own domain**: its zone must first be added to the global stack as in spec
  002; that is a separate change.
- **The Pages provider shows drift on every plan**: the build guide warns of this; the plan's
  research decides how to keep the plan empty, and the projects stay in their own module so they can
  be dropped if Pages misbehaves.
- **Someone connects a repository to a project in the dashboard**: it is drift, caught by the weekly
  drift check, and an incident (constitution I).

## Requirements *(mandatory)*

### Functional Requirements

**Backup stores**

- **FR-001**: The global stack MUST create two R2 buckets, `ai-backups-prod` and
  `ai-backups-staging`, through an `r2` module (constitution V) that configures no providers.
- **FR-002**: Both stores MUST be private: no public bucket access, no public domain, no custom
  domain, and no anonymous read or list.
- **FR-003**: `ai-backups-prod` MUST delete every object 30 days after it was written, and
  `ai-backups-staging` 7 days after; the number of days MUST be a validated input per store. If the
  day-31 proof shows the lock and the expiry colliding on the same day, prod's expiry becomes 31
  days (plan research R2); that change amends this requirement and SC-004 in the same PR.
- **FR-004**: Both stores MUST abandon uploads left unfinished for 7 days.
- **FR-005**: A plan that deletes or replaces either store MUST be blocked unless the PR carries the
  `allow-destroy` label and states why and the rollback path (constitution VI).
- **FR-006**: The global stack MUST output both store names and the R2 endpoint, and never a key.

**Backup keys**

- **FR-007**: The prod backup key MUST work only on `ai-backups-prod` and the staging key only on
  `ai-backups-staging`; each MUST be refused on the other store, on every other bucket and on every
  other product. These keys exist already (spec 001, FR-018) and MUST NOT be widened.
- **FR-008**: Neither key MAY change a store's settings or rules or make it public.
- **FR-009**: `ai-backups-prod` MUST lock every object against deletion and overwrite for 30 days
  after it was written, matching its expiry; the lock MUST NOT outlast the expiry, so the expiry
  rule can still delete each backup on day 30. `ai-backups-staging` MUST have no lock. Changing or
  removing the lock MUST make a test fail.
- **FR-010**: The keys MUST reach pons only through the prod vault secrets `pons-r2-backup-prod` and
  `pons-r2-backup-staging` made by bootstrap, each naming its store and the endpoint. No person types,
  copies or reads a key, and no key is an input, a tfvars value, a GitHub secret or an output.
- **FR-011**: Key rotation MUST be possible without a code change and without a person seeing the
  key; the steps MUST be in `docs/runbook.md`.

**Sites**

- **FR-012**: The global stack MUST create one Pages project per site through a `pages` module, each
  with its production branch and custom domain: `site` on `www.appliedintelligent.com`, `blog-1`
  on `blog.appliedintelligent.com`, `blog-2` on a second subdomain of appliedintelligent.com named by
  the owner. Each domain's DNS record MUST be in code in the global stack, the adopted `www` A record
  MUST be replaced, and global's check for records not in code MUST keep passing.
- **FR-013**: No project MAY have a repository connected in the Cloudflare dashboard; deploys arrive
  only by upload from fabrica's CI.
- **FR-014**: Each site domain MUST be served over HTTPS only, with TLS 1.2 or later (the zone's
  existing settings).
- **FR-015**: The site-deploy token MUST be created in code (spec 001) and MUST be refused on every
  product other than Pages. It is Pages-only, not deploy-only: Cloudflare offers no narrower scope,
  so its account-wide reach within Pages is an accepted, recorded gap (Q3). It
  reaches fabrica's CI by the owner's copy of bootstrap's sensitive output (spec 001 FR-020), which
  the runbook describes. The global stack MUST output each project's name and default subdomain,
  never the token.

**Alerting (same change)**

- **FR-016**: Total R2 storage in the account MUST be checked weekly against 8 GB; above it, the
  run fails and opens an issue naming runbook `r2-usage`, severity "warning". Cloudflare's usage
  notification needs a Pro plan and does not cover R2 storage (plan research R4); if that changes, a
  native alert may replace the check.
- **FR-017**: Each new public site domain MUST have one outside uptime monitor on the outside
  monitoring service's free plan, created paused until the site's first deploy is proved, with one
  input to turn it on.
- **FR-018**: Every alert and monitor MUST carry a severity and name its entry in `docs/runbook.md`;
  the runbook MUST gain entries for the R2 usage check, a site being down, restoring from a backup
  store, backup and deploy key rotation, and a custom domain stuck pending.

**Tags, tests and proofs**

- **FR-019**: Where the provider allows tags or labels, resources MUST carry `env`, `role`,
  `stack = "global"` and `managed_by = "terra"`; R2 buckets and Pages projects have no tags, so the
  module README records this gap.
- **FR-020**: Plan-only tests with mocked providers MUST assert: both stores private; 30-day and
  7-day expiry; the 30-day lock on prod only; 7-day unfinished-upload rule on both; one project, domain, DNS record and monitor per
  site; no repository connection; the 8 GB threshold; no key or token in any output.
- **FR-021**: After the apply, proofs recorded in `docs/proofs/` MUST show: each backup key confined
  to its store (list, read, write, delete refused on the other); the prod key refused when deleting
  or overwriting a locked prod backup; neither key can change its store's rules; each token's
  policy, read back, names only its own bucket and only object rights; no server, uat or dev
  identity can read either backup secret; and
  reach another product; both stores private and unreadable without credentials; the expiry rules
  read back; a test backup gone after its expiry (a day-31 and day-8 check, as in spec 007's day-32
  check); a test page deployed by the site-deploy token and served on its custom domain over HTTPS;
  the token refused outside Pages. Keys are used by a machine; no person sees them. This also closes
  spec 001's deferred proof of R2 key confinement.
- **FR-022**: The build guide MUST be updated where this brief differs from it: R2 keys are made in
  code by bootstrap and delivered through the prod vault, not by hand in the dashboard.

### Key Entities

- **Backup store**: a private R2 bucket; attributes: name, app environment served (prod or staging),
  expiry days, unfinished-upload days, lock days (30 on prod, none on staging).
- **Backup key**: an R2 key from bootstrap, one per store, confined to it, delivered through a prod
  vault secret read by pons.
- **Site**: a Pages project; attributes: name, production branch, custom domain, DNS record, uptime
  monitor.
- **Site-deploy token**: the account token ("Pages Write", account-wide) that fabrica's CI uploads
  builds with; copied by the owner from bootstrap's sensitive output into fabrica's CI secrets.
- **Usage check**: weekly, R2 storage against 8 GB, severity warning, runbook entry `r2-usage`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After the apply, the global plan shows 0 changes and the weekly drift check stays
  empty.
- **SC-002**: 100% of cross-store attempts with the backup keys are refused, and 100% of same-store
  attempts succeed.
- **SC-003**: 100% of attempts to list or read either store without credentials are refused.
- **SC-004**: Prod backups older than 30 days and staging backups older than 7 days are gone within
  2 days of passing that age; no younger backup is removed by the rules.
- **SC-005**: Keys and tokens are seen by 0 people: they appear in 0 plans, comments, outputs or log
  lines; the site-deploy token is seen only by the owner, when copying it into fabrica's CI.
- **SC-006**: A test page uploaded by fabrica's CI credential is served on its custom domain over
  HTTPS within 5 minutes, with no dashboard step.
- **SC-007**: Each new site domain is watched by an outside monitor, and the owner is emailed within
  one check interval of it going down once the monitor is on.
- **SC-008**: The monthly bill for this brief is 0 USD on the next Cloudflare and Better Stack
  invoices.
- **SC-009**: Each guard in FR-020, when removed on a scratch branch, makes at least one test fail.

## Assumptions

- The two R2 backup keys, their prod vault secrets and pons's read access exist from spec 001 and
  already name these two stores; until the stores exist the keys work on nothing.
- The site-deploy token exists from spec 001 with "Pages Write" across the account; spec 001 left
  open whether Pages' own repository connection could replace it. The user's description rules that
  connection out, so the token stays.
- R2 is already enabled on the Cloudflare account (it needs a payment method on file even within
  the free tier); if not, enabling it is a one-time owner step outside code, recorded in the proofs.
- The everyday Cloudflare token can manage R2 buckets and Pages ("Workers R2 Storage Write" and
  "Pages Write" are among its account permissions, spec 001); if it lacks a right this brief needs,
  the bootstrap change ships first, in this brief.
- What is backed up, how often, encryption before upload, and the restore procedure are pons's work;
  media backups to R2, if wanted, are also pons's decision.
- Site content and the deploy workflow are fabrica's; this brief only proves a test page.
- The 8 GB threshold leaves room for a night's growth before 10 GB; it is a validated input.
- The outside monitoring service's provider and API token already exist (spec 004); its free plan
  allows 10 monitors, 2 of which are used.
