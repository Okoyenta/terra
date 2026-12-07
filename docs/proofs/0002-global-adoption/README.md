# Proof 0002: global stack adoption

Spec 002 (`specs/002-global-budget-domains/`). This file collects the evidence for each owner step.

## T015: first inventory (2026-12-07)

- **Token**: `temp-inventory-2026-12-07`, a custom read-only token created by hand in the
  Cloudflare dashboard (Zone Read, DNS Read, Zone Settings Read, Registrar Domains Read, Account
  API Tokens Read; this account's zones only; TTL ending 2026-12-08). It reached the scripts only
  through the clipboard and was never printed or saved. Deleted by the owner on 2026-12-07,
  after T016.
- **Run**: `scripts/cloudflare-inventory.sh` with `--tenancy` (OCI CLI 3.97.1, owner's profile),
  output in [`inventory-t015.json`](inventory-t015.json). The formal adoption reference is the
  re-run just before PR 3 (T034).

| Item | Result |
|---|---|
| Zones | 1: `appliedintelligent.com` (`03ae8100378edd2e7c4174de49984350`), type `full`, `active` |
| DNS records | 21: 7 A, 3 MX, 8 NS, 3 TXT; 4 proxied; none with a comment or tags |
| Zone settings | `always_use_https = off`, `min_tls_version = 1.0` |
| Expected imports for PR 3 | 24 (1 zone + 21 records + 2 settings) |
| Registration | Not at Cloudflare Registrar: registered at Spaceship (owner, 2026-12-07); DNS only on Cloudflare. Registrar `registrations` list empty, single-domain read 404. Recorded as exception E3 (plan.md). Owner checked at Spaceship on 2026-12-07: auto-renew on; transfer lock and privacy not yet confirmed |
| OCI budgets | 0: PR 2 creates the budget, nothing to import |

Findings acted on:

- The Registrar permission group is named `Registrar Domains Read` (no colon), listed with the
  permission-groups API. Fixed in `bootstrap/variables.tf`.
- Cloudflare's `registrar/domains` endpoint reached end of life on 2026-09-27. The inventory and
  the design now use `registrar/registrations/{domain}` (spec 002 research.md R1).
- `TF_VAR_EVERYDAY_ZONE_IDS` in `identity-plan` and `identity-apply` set to
  `["03ae8100378edd2e7c4174de49984350"]`. PR #9's bootstrap plan with it:
  `0 to import, 2 to add, 0 to change, 0 to destroy`.

## PR 3: adoption

- **Reference inventory**: [`inventory-t015.json`](inventory-t015.json), taken the same day. In place
  of a separate re-run (T034), the PR plan itself runs the unmanaged-zone and unmanaged-record
  guards against the live account with the `global-plan` token: a zone or record added since the
  inventory fails that plan.
- **Inventory fix**: the T015 inventory wrote `proxied: false` as `null` (`.proxied // null`);
  the script now keeps `false`. The code uses `proxied = false` for the three unproxied A records.
- **expected_imports**: 1 zone + 21 records + 2 settings = **24**. The plan must read
  `24 to import, 0 to add, 0 to change, 0 to destroy`.
- **Registration**: not checked, exception E3 (Spaceship).
- **PR plan** (#12): `24 to import, 0 to add, 0 to change, 0 to destroy`, first run. Both guards
  read the live account during the plan (zones and records) and found nothing unmanaged.
- **Apply** (2026-12-07, run 47850311266): `24 imported, 0 added, 0 changed, 0 destroyed`.
- **Fresh plan after apply** (FR-009): drift check run 47850547034, `-detailed-exitcode` = 0
  (no changes), no drift issue opened. The drift workflow keeps the plan text in its artifact only
  when it finds drift, so the exit code is the record here.
- **Public DNS after apply** (DNS-over-HTTPS via 1.1.1.1, 2026-12-07):

  | Query | Answer | As inventoried |
  |---|---|---|
  | A appliedintelligent.com, www, lab | 204.168.176.4 | yes (unproxied) |
  | A admin | 172.67.156.240, 104.21.89.70 | yes (proxied: Cloudflare edge) |
  | MX appliedintelligent.com | 6 route1, 61 route2, 69 route3 .mx.cloudflare.net | yes |
  | TXT appliedintelligent.com | google-site-verification, SPF | yes |
  | NS main., stage. | no answer | delegations to AWS Route 53; the result depends on AWS, unchanged by this adoption |

- **Owner checks still to do** (T039): load each site (www, admin, auth, customer, dash, lab) and
  send and receive one test email through the MX routes; record the results here.

## Success criteria (T053, 2026-12-07)

| SC | Status | Evidence |
|---|---|---|
| SC-001 all inventoried objects under code, 0/0/0 | **Met** for zone and records (24 imported, 0 added, 0 changed, 0 destroyed). The registration is not under code: exception E3 (Spaceship) | apply run 47850311266 |
| SC-002 plan after adoption 0 changes, stays 0 | **Met so far**: drift runs 47850547034 and 47855125602 exit 0. Ongoing via the weekly check | this file; drift issue list empty |
| SC-003 no site/email outage from adoption | **Met for DNS**: public answers identical to the inventory. The sites admin, auth, dash, apex, www and lab were already down at their origins before adoption (see 0002-global-secure-transport.md baseline). **Open**: the owner's test email | this file |
| SC-004 HTTPS redirect, TLS < 1.2 refused, email works | **Met** on all four proxied hosts (301, TLS 1.1 refused). Unproxied hosts are out of scope for these settings. **Open**: the owner's test email | 0002-global-secure-transport.md |
| SC-005 budget reads back exactly; first alert received | **Met** for read-back. **Open**: the first real alert email | budget.md |
| SC-006 hand change caught by drift, one issue | **Open**: owner drill T045 (quickstart.md §5) | — |
| SC-007 0 USD added | **Met**: budgets, alert rules, zone records and settings are free; no paid Cloudflare feature enabled | PR descriptions |
