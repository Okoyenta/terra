# Feature Specification: Sites on Any Domain — one wildcard route per domain, and a registry repository for site images

**Feature Branch**: `017-sites-any-domain`

**Created**: 2026-12-30

**Status**: Draft

**Input**: User description: "Let our deployment repository put sites online at any subdomain of our
domains on Cloudflare without a change here for each site. For each domain in one list, every unused
subdomain is routed once through the app server's existing tunnel to its web proxy, and the domain
itself can be routed the same way. The existing addresses keep their own records and their access
logins, and win over the wildcard. One registry repository holds site images rebuilt for our Arm
servers, readable by the existing fetch-only login. Adding a domain is one entry. Done means: an unused
subdomain of each listed domain reaches the app server's proxy over HTTPS; every existing address
answers exactly as before; adding a second domain takes one entry; and the cost is zero."

Source: `brainstorm/18-brainstorm-sites-on-any-domain.md`. Needed by pons brief 9.

## Clarifications

### Decided by the owner, 2026-12-29 (brief 18)

- **Adding the zone**: the owner adds each new domain to Cloudflare by hand; terra adopts it, as it did
  `appliedintelligent.com`, and gives it the wildcard and the optional apex in one entry.
- **Exposure**: the wildcard on `appliedintelligent.com` is accepted. Unknown names get the web proxy's
  not-found page.
- **Monitors**: hosted sites get no outside monitor; the free plan's 10 stay for product APIs. pons
  alerts on the sites' health from inside.
- **Team-only sites** come later, each with an Access application from terra.

### Session 2026-12-30

- Q: Is the static sites half of brief 18 part of this feature? → A: No, a later spec (the owner's final
  answer, after first including it). Publishing a static site at its own DNS record needs a credential that
  can change every record of a domain, sign-in and mail included, and fabrica has no workflow to use it yet.
  The later spec first tries forwarding through the web proxy on `app`, which needs no DNS rights but makes
  static sites depend on `app`, unlike pons brief 9. It also carries the constitution amendments.
- Q: What is kept for it here? → A: Product names may not start with `site-`, so those project names stay free.

## Scope & Impact *(required by the constitution)*

| Item | Value |
|---|---|
| Stacks affected | `global` (adopts listed domains; accepts each wildcard and routed apex as prod's), `prod` (the wildcard and apex routes on `app`'s existing tunnel; the site image repository), `bootstrap` (the everyday Cloudflare credential's zones follow the domains list). `uat` and `dev` are unchanged. |
| Resources added | For `appliedintelligent.com`: 1 wildcard record and 1 wildcard route on `app`'s tunnel (its apex is already routed). Once: 1 private registry repository, `fabrica/sites`. For each later domain: its adopted zone, records and two transport settings, 1 wildcard record and route, and optionally 1 apex record and route. |
| Rules changed | Product names may not start with `site-` (reserved for the later static sites spec). |
| Resources changed | `app`'s tunnel configuration, in place. No existing record, zone setting, Access application, monitor or server changes. The image clean-up learns to protect the site images in use. |
| Monthly cost | 0 USD. Wildcard records, tunnel routes, zones on the free plan and the free certificate cost nothing. Site images share the existing free 20 GiB of storage, which already warns at 16 GiB. Registering a domain is the owner's purchase and outside this feature. |
| uat test required | No. No server, image, boot step, server module or network rule changes; the routes are tunnel configuration held at Cloudflare. |

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Any unused subdomain reaches the web proxy (Priority: P1)

pons puts a site online at a new subdomain of a listed domain by configuring the web proxy only. The
address already works: nobody opens a pull request in terra.

**Why this priority**: This is the feature. Without it each site needs changes in three repositories.

**Independent Test**: After the applies, open a random, never-used subdomain of
`appliedintelligent.com` from outside and confirm the answer comes from the web proxy on `app`.

**Acceptance Scenarios**:

1. **Given** the applies, **When** anyone opens an unused subdomain over HTTPS, **Then** the certificate
   is valid and the request reaches the web proxy on `app`, with no Access login.
2. **Given** a name no site uses, **When** it is opened, **Then** the web proxy's own not-found answer is
   returned, not a site's content and not a Cloudflare error.
3. **Given** a site that pons configures at an unused subdomain, **When** it is opened, **Then** it
   answers there with no change in terra.
4. **Given** the same address over plain HTTP, **When** it is opened, **Then** it redirects to HTTPS.

---

### User Story 2 - Every existing address behaves exactly as before (Priority: P1)

Existing names keep their own records, destinations and Access logins. The wildcard serves only names
that have nothing of their own.

**Why this priority**: The wildcard sits beside sign-in, SSH, Grafana, dev and mail. If it took over one
of them, it would cause an outage or put a protected address in the wrong place.

**Independent Test**: Record the answer of every existing address before the apply (status, redirect,
Access login or not), repeat after it, and compare.

**Acceptance Scenarios**:

1. **Given** the before and after lists, **When** they are compared, **Then** every existing address has
   the same status, destination and login behaviour.
2. **Given** an address behind Access (`grafana`, `auth-admin`, `code`, `vscode`, `ssh-*`), **When** it is
   opened without a login, **Then** Access still asks for one.
3. **Given** the `app` tunnel, **When** its routes are read in the order they are tried, **Then** every
   exact name comes before any wildcard, and refusing unmatched names stays last.
4. **Given** the global and prod plans, **When** they are read, **Then** no existing record, zone setting,
   Access application or monitor is changed, replaced or destroyed.
5. **Given** the domain's mail and verification records, **When** they are looked up after the apply,
   **Then** they are unchanged.

---

### User Story 3 - Adding a domain is one reviewed entry (Priority: P1)

The owner adds a domain to Cloudflare, then adds one entry to the domains list. The domain is adopted and
gets its wildcard, its secure-transport settings and, if asked, its apex.

**Why this priority**: The owner intends to add more domains. Several places to edit means one is
forgotten.

**Independent Test**: On a scratch branch, add a made-up second domain and run the plan-only tests:
exactly that domain's resources are added and no other file changes.

**Acceptance Scenarios**:

1. **Given** a second entry with the apex on, **When** the plans run, **Then** they add only that domain's
   adoption, wildcard and apex.
2. **Given** a second entry with the apex off, **When** the plans run, **Then** the domain itself is not
   routed.
3. **Given** a second entry, **When** the credentials are checked, **Then** the everyday credential's
   access to the new domain comes from the same entry, with no second list to update.
4. **Given** an entry that is malformed, repeated, or asks for an apex that is already routed or holds a
   conflicting record, **When** the plan runs, **Then** it fails and names the entry.
5. **Given** a listed domain the owner has not yet added to Cloudflare, **When** the plan runs, **Then**
   it fails and does not create the domain.

---

### User Story 4 - Site images have one private home (Priority: P2)

fabrica rebuilds site images for the Arm servers and publishes them to one repository. The production
servers fetch them by fingerprint with the login they already use.

**Why this priority**: Sites that need a container depend on it, but the routing is useful without it.

**Independent Test**: Publish a test image with the existing publishing login, fetch it by fingerprint on
`app` with the existing fetch-only login, and confirm that login cannot publish or delete.

**Acceptance Scenarios**:

1. **Given** the apply, **When** the repository is inspected, **Then** it is private and empty.
2. **Given** a published site image, **When** `app` fetches it by fingerprint with the existing login,
   **Then** it succeeds, and no new credential exists.
3. **Given** many sites sharing the repository, **When** the daily clean-up runs, **Then** it never removes
   an image that pons's files name as current or previous, whatever its age or position.

---

### Edge Cases

- **First match wins in the tunnel.** Routes are tried in order, so a wildcard listed early would take
  `auth`, `staging`, the product APIs and `ssh-app`. The order is a requirement (FR-004), not a side effect
  of how names sort.
- **Names that hold only other records.** A name with any record of its own, such as the mail subdomain
  `alerts`, is not covered by the wildcard. It stays unreachable as a website, as today.
- **An existing name is removed.** The wildcard then takes it over: instead of failing to resolve, the name
  reaches the web proxy's not-found page. This also applies while a name is being replaced.
- **A name used on both sides.** If a new product or server name equals a subdomain pons already uses for a
  site, the exact record wins and the site disappears from that address. terra cannot see pons's names, so
  the contract and the runbook require checking them first.
- **Deeper names.** The free certificate covers the domain and one level below it. `a.b.<domain>` is not
  supported.
- **The web proxy or `app` is down.** Every hosted site is down together; the existing server and tunnel
  alarms cover this.
- **Unknown names draw scanners.** Requests for random names now reach the web proxy, where they
  previously did not resolve. The owner accepted this.
- **A domain is removed from the list.** Its sites go offline. The domain and its records must not be
  deleted from Cloudflare as a side effect.
- **A record made by hand** in a listed domain still fails the global plan and drift check. A hand-made
  wildcard that does not point to a tunnel fails too.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The repository MUST hold one domains list. An entry MUST be the only repository change
  needed to adopt a domain and route it; `appliedintelligent.com` MUST be the first entry.
- **FR-002**: For each listed domain, every subdomain one level deep that has no record of its own MUST be
  routed through `app`'s existing tunnel to its local web proxy, publicly and without an Access login.
- **FR-003**: Each entry MUST be able to route the domain itself the same way, off unless asked for.
  `appliedintelligent.com`'s existing apex route MUST stay as it is.
- **FR-004**: Exact names MUST take precedence over the wildcard, both in the domain's records and in the
  tunnel's route order, whatever the order of the lists they come from.
- **FR-005**: No existing record, zone setting, Access application, monitor or destination MAY change.
- **FR-006**: The guard against hand-made records MUST accept a wildcard or routed apex only when it
  points to a tunnel, and MUST keep failing for every other unlisted record.
- **FR-007**: Every listed domain MUST redirect HTTP to HTTPS and require TLS 1.2 or later.
- **FR-008**: The everyday credential's zones MUST derive from the domains list and MUST stay limited to the
  listed domains.
- **FR-009**: The plan MUST fail, naming the entry, for a malformed or repeated domain, a domain missing
  from Cloudflare, or a wildcard or apex that conflicts with an existing record or route.
- **FR-010**: Removing an entry MUST NOT delete the domain or its adopted records from Cloudflare.
- **FR-011**: There MUST be one private repository, `fabrica/sites`, for site images. The existing
  publishing and fetch-only logins MUST work with it unchanged; no credential is added.
- **FR-012**: The image clean-up MUST keep every site image that pons's files name as current or previous,
  for every site sharing the repository, and MUST delete nothing when those files cannot be read.
- **FR-013**: Hosted sites MUST get no outside monitor. This exception to constitution X, its reason and
  the trigger for ending it MUST be recorded beside the domains list and in the plan.
- **FR-014**: No server, public IP, inbound rule or Access application MAY be added.
- **FR-015**: `docs/runbook.md` MUST gain an entry for adding and removing a domain, including the owner's
  steps at Cloudflare and the order of the applies.
- **FR-016**: A contract for pons and fabrica MUST state: which names are free to use, that exact names win,
  the one-level limit, the not-found answer for unknown names, the health alerts pons owes, and how site
  images are published, named and protected from clean-up.
- **FR-017**: Plan-only tests MUST guard FR-001 to FR-012 and FR-019 without cloud credentials, including a second
  made-up domain and the route order.
- **FR-018**: Real-world checks, including the before and after comparison of existing addresses, MUST be
  recorded in `docs/proofs/0017-sites-any-domain.md`.
- **FR-019**: terra MUST refuse a product name that starts with `site-`.
- **FR-020**: This feature MUST NOT add a credential, create a static site project, or accept DNS records made
  outside terra, other than another stack's tunnel records.

### Key Entities

- **Domain entry**: a domain name, what adoption needs, and whether the domain itself is routed. The only
  place a domain is added.
- **Wildcard route**: one per domain; sends every name without its own record to the web proxy on `app`.
- **Existing address**: a name with its own record; always wins over the wildcard.
- **Site image repository**: one private store shared by all sites; images are identified by fingerprint.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For each listed domain, 10 out of 10 requests to random unused subdomains reach the web proxy
  over HTTPS with a valid certificate.
- **SC-002**: 100% of existing addresses give the same answer and login behaviour before and after.
- **SC-003**: pons puts a new site online at an unused subdomain with zero changes in terra.
- **SC-004**: A trial second domain takes exactly one new entry and adds only that domain's resources.
- **SC-005**: A site image is published and then fetched by fingerprint on `app` with zero new credentials.
- **SC-006**: A clean-up trial with more than 5 sites in the shared repository, all images older than 30
  days, removes none that are in use.
- **SC-007**: The monthly bill stays 0 USD and the number of outside monitors does not change.

## Assumptions

- Adding a domain needs two owner actions outside the repository: adding it to Cloudflare, and approving
  the applies. "One entry" counts repository changes.
- The everyday credential's zones come today from a hand-kept GitHub secret; FR-008 replaces that second
  list, which is why `bootstrap` is affected.
- The clean-up protects one current and one previous image per repository name today. Many sites sharing one
  repository need the rule extended, which is a linked change with pons because it depends on the form of
  its files.
- New domains use the free plan and full Cloudflare DNS. Mail for them is out of scope beyond adopting the
  records they already have.
- Production sites run on `app`. pons decides which site answers at which name, and staging sites, if any,
  use the same mechanism under names pons chooses.
- Existing addresses are compared with their state just before the apply. On 2026-12-30 `lumen` answered 522
  and `auth` and `lumen-api` answered 404; those are not faults of this feature.
- pons brief 9's programs on `app` (its pull requests a and c) can start after this feature. Its static sites
  (pull request b) wait for the later spec.
- Out of scope: static sites on Pages, buying or moving domains, sites only the team may open, deeper subdomains, mail, and the
  sites themselves.
