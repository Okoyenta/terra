# Feature Specification: Global Stack — Budget, Domain Adoption and Drift Check

**Feature Branch**: `002-global-budget-domains`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Bring our account-wide resources under code: a tenancy budget
of 20 USD a month that emails the owner at 1 USD of any spend, at 50%, at 100% and on forecast; and
our existing Cloudflare domains. The domains are live and some carry real DNS records such as email
and site records, so adopting them must change nothing. Every existing zone and record is brought
under code exactly as it is, and the proof is a plan that shows zero changes. The domain
registration settings (auto-renew, transfer lock, privacy) are also managed. Only after adoption,
in a separate small change, are always-HTTPS and a minimum of TLS 1.2 switched on, with sites and
email checked afterwards, so that any breakage points to one change. A weekly drift check plans the
global stack. When anything has changed outside code, it opens or updates a single drift issue
containing the plan and fails the run, because drift is treated as an incident. The cost is zero."

## Clarifications

### Session 2026-12-07

- Q: Approve the five spec deltas found in planning (plan.md D1–D5)? → A: Approved by the owner.
  D1: Cloudflare provider v5 has no registrar resource, so registration settings are declared in
  code and verified in every plan; changing one is a deliberate dashboard step followed by a code
  update (FR-007, exception E1). D2: the read-only token reads all zones in the account plus
  Registrar (FR-020). D3: adoption also imports always-HTTPS and minimum TLS at their current values
  (FR-011, FR-013). D4: plan counts and the apply count check include imports (FR-008). D5: an
  unmanaged zone or record fails every global plan and apply, not only the drift check (FR-010;
  applies see records only).

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `global` (new). `bootstrap` gains a small credential change (FR-019, FR-020): the everyday Cloudflare token covers every adopted zone, and a new read-only Cloudflare token (all zones and Registrar, read) is held by the everyday plan and apply environments. |
| Resources added | One tenancy budget with four alert rules. No new Cloudflare resources: zones, DNS records and domain registrations already exist and are adopted. A scheduled drift-check workflow. |
| Resources changed | Adoption changes nothing. The second, separate change switches on always-HTTPS and minimum TLS 1.2 on every adopted zone (two settings per zone). |
| Monthly cost | 0 USD. OCI budgets and their alerts are free; zone settings and DNS records are on Cloudflare's free plan; domain renewals are already paid today and their cost does not change; the weekly drift check runs within the repository's free CI allowance. |
| uat test required | No. Nothing here is server-level. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The owner is warned by email before cloud spend surprises them (Priority: P1)

The owner runs the company on their own money and expects the cloud bill to be zero. A monthly
budget of 20 USD covers the whole tenancy. The owner receives an email the moment any real spend
reaches 1 USD, again when actual spend reaches 50% (10 USD) and 100% (20 USD), and when the month's
forecast spend is on track to exceed 20 USD.

**Why this priority**: The constitution requires the budget to exist before any server is created,
so it blocks every later brief. It is independent of Cloudflare and delivers value alone.

**Independent Test**: Apply the global stack with only the budget, then read the budget and its
alert rules back from the cloud account and confirm the amount, the four thresholds, their types
(actual or forecast) and the recipient. A plan immediately after shows no changes.

**Acceptance Scenarios**:

1. **Given** no budget exists, **When** the global stack is applied, **Then** exactly one
   tenancy-wide monthly budget of 20 USD exists with alerts at 1 USD actual, 50% actual, 100%
   actual and 100% forecast, each emailing the owner's alert address.
2. **Given** the budget exists, **When** someone edits or deletes it in the console, **Then** the
   next drift check reports it as drift (User Story 4).
3. **Given** a change that would remove the budget or its alerts, **When** it is planned, **Then**
   the reviewer sees the removal in the posted plan and the change is rejected, because the
   constitution forbids removing the budget.

---

### User Story 2 - Live domains come under code with zero changes (Priority: P1)

Every domain in the Cloudflare account is live; some carry email (MX, SPF, DKIM, DMARC) and site
records. The owner brings every zone, every DNS record and every domain's registration settings
(auto-renew, transfer lock, WHOIS privacy) under code exactly as they are today. The proof that
nothing moved is the plan: it adopts existing objects and adds, changes and destroys nothing. Once
adopted, a second plan shows no changes at all.

**Why this priority**: Every later brief that touches DNS (tunnels, sites, monitors) needs the
zones under code first, and a careless takeover could break email or the sites, the most
visible failure the company could have.

**Independent Test**: Inventory every zone, record and registration setting from Cloudflare before
the change. Open the pull request and confirm its posted plan shows only adoptions, with 0 to add,
0 to change and 0 to destroy, and that the number adopted equals the inventory count. After the
apply, a fresh plan shows no changes, and a DNS lookup of every record returns the same answer as
before.

**Acceptance Scenarios**:

1. **Given** the inventory taken before the change, **When** the adoption pull request is planned,
   **Then** the plan adopts every zone, every DNS record and every domain registration in the
   inventory and shows 0 to add, 0 to change, 0 to destroy.
2. **Given** the plan shows any difference for an adopted object, **When** the owner reviews it,
   **Then** the code is corrected until the difference is gone; Cloudflare is never edited to match
   the code.
3. **Given** the adoption is applied, **When** a fresh plan runs, **Then** it reports no changes.
4. **Given** the adoption is applied, **When** the owner checks every site and sends a test email
   to and from every domain that has email, **Then** all behave exactly as before.
5. **Given** a record or zone exists in Cloudflare but is missing from the code, **When** the
   adoption is reviewed, **Then** the gap is visible (FR-010) and the change does not merge until
   it is closed or recorded as an exception.

---

### User Story 3 - Secure transport is switched on in its own small change (Priority: P2)

After adoption has been applied and verified, a second, separate pull request switches on
always-HTTPS and a minimum TLS version of 1.2 on every adopted zone, and nothing else. Its plan
shows only those setting changes. After it is applied the owner checks every site and every
domain's email, so any breakage points to this one change and can be undone by reverting it.

**Why this priority**: It improves security but is not needed by later briefs, and it must come
after User Story 2 by design.

**Independent Test**: Open the settings pull request and confirm the plan changes only the two
settings per zone, with nothing added or destroyed. After the apply, request each site over plain
HTTP and confirm a redirect to HTTPS; attempt a TLS 1.0 and a TLS 1.1 connection and confirm both
are refused; confirm TLS 1.2 or later succeeds; send and receive a test email on every domain with
email.

**Acceptance Scenarios**:

1. **Given** the adoption is applied and a plan is clean, **When** the settings pull request is
   planned, **Then** it changes exactly two settings on each adopted zone and nothing else.
2. **Given** the settings are applied, **When** a site is requested over HTTP, **Then** it
   redirects to HTTPS.
3. **Given** the settings are applied, **When** a client offers only TLS 1.0 or 1.1, **Then** the
   connection is refused.
4. **Given** the settings are applied, **When** the post-change checks find a broken site or email,
   **Then** the owner reverts this pull request alone and the previous behaviour returns.

---

### User Story 4 - Changes made outside code are caught within a week (Priority: P2)

Every week, without anyone starting it, a drift check plans the global stack with read-only
credentials. When the plan is not empty, or when the account holds a zone or DNS record the code
does not know about, the check opens a single `drift` issue (or updates the one already open) with
the plan, and the run fails so the owner is notified. Drift is an incident.

**Why this priority**: It keeps "nothing by hand" true over time, but has nothing to watch until
User Stories 1 and 2 are applied.

**Independent Test**: With a clean stack, run the check by hand and confirm it passes and touches no
issue. Change one adopted setting by hand in a console, run the check, and confirm it fails and
opens one `drift` issue with the plan. Run it again and confirm the same issue is updated, not a
second one opened. Add a DNS record by hand and confirm the check fails and names it. Revert both
hand changes.

**Acceptance Scenarios**:

1. **Given** the stack matches the code, **When** the weekly check runs, **Then** it succeeds and
   opens or edits no issue.
2. **Given** a managed object was changed outside code, **When** the check runs, **Then** it fails
   and opens a `drift` issue containing the plan.
3. **Given** a `drift` issue is already open, **When** the check finds drift again, **Then** it
   updates that issue with the newest plan and does not open a second one.
4. **Given** a zone or DNS record was created by hand in Cloudflare, **When** the check runs,
   **Then** it fails and the issue names the unmanaged zone or record.
5. **Given** the plan itself errors (for example an expired credential), **When** the check runs,
   **Then** the run fails and the error is visible to the owner; it is never reported as clean.

---

### Edge Cases

- **A record cannot be expressed exactly in code** (for example a provider default the code would
  reset, an unusual record type, or a record Cloudflare manages for another product such as email
  routing): the code is adjusted until the plan is empty; if that is impossible, the record stays
  outside code only with a recorded exception (reason and end trigger) and the drift check ignores
  that one record by name.
- **A domain is not registered at Cloudflare Registrar**, or a registration setting cannot be
  changed for its extension (some extensions do not allow WHOIS privacy or transfer lock): its zone
  and records are still adopted; the registration settings that cannot be managed are listed in the
  spec's exceptions with the reason, not silently skipped.
- **Someone changes a record by hand between the inventory and the apply**: the adoption plan shows
  a difference, so the change does not merge until the code or the inventory is reconciled.
- **A record carries a value that must not be public in the repository** (for example a
  verification token): DNS records are publicly resolvable, so their values are not secrets; any
  value that is a credential is treated as a finding and rotated, not committed.
- **Budget alert email bounces or the address changes**: the alert address is an input, changed by
  pull request; the read-back proves the recipient, and the first real alert email confirms delivery
  (FR-004).
- **Forecast alert fires early in the month on a tiny spend** with a high projection: this is
  intended; any spend at all is unexpected.
- **The drift check's own credential expires or is revoked**: the run fails (Story 4, scenario 5),
  which is how the owner learns the credential needs rotating.
- **The drift check runs while an apply holds the state lock**: it waits for the lock or fails;
  it never plans without the lock.
- **Drift is found and fixed by hand back to the coded value**: the next check is clean; the open
  `drift` issue is closed by the owner after recording the cause.
- **A new domain is bought later in the dashboard** (purchase is manual by design): it shows up in
  the next drift check as an unmanaged zone and is adopted through a pull request.

## Requirements *(mandatory)*

### Functional Requirements

**Budget**

- **FR-001**: The global stack MUST create exactly one monthly budget of 20 USD covering the whole
  tenancy.
- **FR-002**: The budget MUST have four alerts, each emailing the owner's alert address: actual
  spend reaching 1 USD; actual spend reaching 50%; actual spend reaching 100%; forecast spend
  reaching 100%.
- **FR-003**: The budget amount and alert address MUST be inputs with validation (amount positive,
  address a valid email form); the alert address MUST NOT be hard-coded in a module.
- **FR-004**: After the first apply, the budget, its four alerts and their recipient MUST be read
  back from the cloud account and match FR-001–FR-002, recorded in `docs/proofs/`. Receipt of the
  first real alert email is recorded when it arrives.

**Domain adoption**

- **FR-005**: Before the adoption change, an inventory MUST be taken of every zone in the
  Cloudflare account, every DNS record in each zone (name, type, content, TTL, proxied state,
  priority and comment where present) and each domain's registration settings, and kept with the
  spec as the reference for the zero-change proof.
- **FR-006**: Every zone and every DNS record in the inventory MUST be adopted into the global stack
  exactly as it is, through the module that owns DNS records, with no record added, changed or
  removed in Cloudflare.
- **FR-007**: Each registered domain's auto-renew, transfer lock and WHOIS privacy settings MUST be
  declared in code at their current values in the adoption change and verified against Cloudflare
  in every plan; any difference MUST fail the plan. Because the Cloudflare provider cannot write
  them, a deliberate change is made in the dashboard by the owner and the code is updated in the
  same pull request, whose plan proves the result (recorded exception E1 in plan.md).
- **FR-008**: The adoption pull request's posted plan MUST show only adoptions — N to import, 0 to
  add, 0 to change, 0 to destroy — and N MUST equal the inventory count. The posted counts and the
  apply's count check MUST include the import count. Any
  difference is fixed in code, never in Cloudflare.
- **FR-009**: After the adoption apply, a fresh plan of the global stack MUST report no changes, and
  this plan MUST be recorded in `docs/proofs/`.
- **FR-010**: The stack MUST be able to tell when Cloudflare holds a zone or DNS record that is not
  in code, and MUST then fail every plan that runs with the read-only token (pull-request plans and the
  drift check) until the item is adopted or recorded as an exception. Unmanaged records also fail
  applies; a new zone is invisible to the zone-limited write token, so it is caught by plans, not
  applies. Records kept outside code by recorded
  exception (Edge Cases) are excluded by name.
- **FR-011**: The adoption change MUST NOT change zone settings, plan, nameservers or any setting
  not already in the inventory. It MUST bring always-HTTPS and minimum TLS version under code at
  their current values, so that FR-013's change is visible as a before-and-after.

**Secure transport (separate change)**

- **FR-012**: Always-HTTPS and minimum TLS 1.2 MUST be switched on in a separate pull request,
  merged only after the adoption is applied and a fresh plan is clean.
- **FR-013**: That pull request's plan MUST change only these two settings on each adopted zone,
  with nothing added or destroyed.
- **FR-014**: After it is applied the owner MUST check every site (HTTP redirects to HTTPS, TLS 1.0
  and 1.1 refused, TLS 1.2+ works) and send and receive a test email on every domain with email,
  and record the results in `docs/proofs/`. The pull request MUST state the rollback path: revert
  it.

**Drift check**

- **FR-015**: A drift check MUST run on a weekly schedule, and be startable by hand, and plan the
  global stack using only read-only credentials.
- **FR-016**: When the plan is not empty or unmanaged zones or records are found (FR-010), the check
  MUST fail and open an issue labelled `drift` containing the plan and the unmanaged items; if an
  open `drift` issue already exists it MUST be updated instead, so at most one is open at a time.
- **FR-017**: When the plan errors, the check MUST fail and never report the stack as clean.
- **FR-018**: The issue and logs MUST NOT contain secret values; sensitive values stay masked as in
  every posted plan.

**Credentials (bootstrap change)**

- **FR-019**: The everyday Cloudflare token MUST cover every adopted zone, and nothing beyond what the global, prod and dev stacks need. This is a
  bootstrap change, applied through the identity pipeline before the adoption is applied.
- **FR-020**: The everyday plan environment, used by pull-request plans and the drift check, MUST
  hold a read-only Cloudflare token that reads every zone in the account (so a newly added zone is
  seen) and the domain registrations, so planning the global stack never uses a credential that
  can write. The apply environment also holds it, for the registration check, so the write token
  never needs Registrar rights.

**General**

- **FR-021**: All global resources MUST be defined through modules (budget, dns, domains) wired by the
  global stack, with typed, described and validated inputs and generated module READMEs.
- **FR-022**: The global stack MUST expose the outputs later stacks need from it (at least the
  zone identifiers by domain name), read one way by other stacks.
- **FR-023**: Every alert and the drift check MUST have a severity and an entry in
  `docs/runbook.md` describing what to do when it fires.
- **FR-024**: Applies of the global stack MUST run only through the existing owner-started,
  count-checked apply pipeline.

### Key Entities

- **Budget**: the tenancy's monthly spending limit (20 USD) and its four alerts (threshold, actual
  or forecast, recipient).
- **Zone**: a domain served by Cloudflare DNS; identified by domain name; holds DNS records and
  settings (always-HTTPS, minimum TLS version).
- **DNS record**: name, type, content, TTL, proxied state, priority and comment, belonging to a
  zone.
- **Domain registration**: a domain held at Cloudflare Registrar with auto-renew, transfer lock and
  WHOIS privacy settings.
- **Inventory**: the snapshot of zones, records and registration settings taken before adoption;
  the reference for the zero-change proof.
- **Drift issue**: the single open issue labelled `drift`, holding the latest drift plan and any
  unmanaged items.
- **Recorded exception**: a record or registration setting deliberately left outside code, with its
  reason and end trigger.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of zones, DNS records and registrations in the inventory are under code, with 0
  added, 0 changed and 0 destroyed by the adoption.
- **SC-002**: The plan after adoption reports 0 changes, and stays at 0 in every weekly check with
  no hand changes.
- **SC-003**: No site or email outage is caused by adoption: every site answers and every domain
  with email sends and receives a test message after the adoption apply.
- **SC-004**: After the secure-transport change, 100% of adopted sites redirect HTTP to HTTPS and
  refuse TLS below 1.2, with email still working on every domain.
- **SC-005**: The budget and its four alerts read back exactly as specified, with the owner's
  address as recipient; the first alert email that real spend triggers is received and recorded.
- **SC-006**: A deliberate hand change to any managed object, or a hand-made DNS record, is
  reported by the next drift check (at most 7 days later, or at once when run by hand), with at
  most one open `drift` issue at any time.
- **SC-007**: The feature adds 0 USD to the monthly bill.

## Assumptions

- "Our existing Cloudflare domains" means every zone in the Cloudflare account at the time of the
  inventory; the inventory is the authoritative list.
- The build guide assumes every domain is at Cloudflare Registrar. The T015 inventory (2026-12-07)
  found otherwise: the only domain, `appliedintelligent.com`, is registered at Spaceship, with
  only its DNS on Cloudflare. Its zone and records are adopted in full. Its registration settings
  (auto-renew, transfer lock, privacy) live at Spaceship, so FR-007 does not apply to it until it
  is transferred; this is recorded exception E3 in plan.md. Buying or transferring a domain stays
  a manual dashboard step.
- The owner's alert address is the same one used by bootstrap for alerts, supplied as an input,
  not committed in a module.
- Thresholds: "50%" and "100%" are of the 20 USD budget, on actual spend; "on forecast" is a
  forecast reaching 100%.
- By default every record is adopted; no record is kept outside code unless the inventory proves it
  cannot be expressed exactly, and then only with a recorded exception.
- The weekly check runs once a week at a fixed time outside working hours; the exact day and time
  are a planning detail.
- A clean drift run does not close an open `drift` issue; the owner closes it after recording the
  cause, as for any incident.
- The constitution's weekly drift check also covers `prod`; prod is added to the check by the brief
  that creates the prod stack, since no prod stack exists yet.
- Out of scope: R2 buckets and Pages projects (brief 8); prod DNS records pointing at tunnels
  (brief 4); Better Stack monitors for existing public hostnames — monitors are added by the brief
  that first puts a hostname under terra's ownership of its service.
