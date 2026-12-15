# Implementation Plan: Product Addresses — API and web app addresses for each product, production and staging

**Branch**: `016-product-addresses` | **Date**: 2026-12-15 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/016-product-addresses/spec.md`

## Summary

One entry per product in a shared, commented `stacks/products.yaml` (first: `lumen: {}`). Global and
prod both read it through a new resource-less `modules/products`, which validates the entry and
derives every name (R1, R3):

- **Global**: Pages projects `<p>` and `<p>-staging` (Direct Upload) with custom domains and proxied
  CNAMEs, via `modules/pages` brought from the `008-global-sites-wip` branch (R5). The API names are
  accepted as prod's (R4). The existing `allow-destroy` guard covers the projects; its pattern gains
  `cloudflare_pages_domain` (R6).
- **Prod**: `<p>-api` and `<p>-api-staging` join the `app` tunnel's routes, public, to Caddy on port
  80; `modules/tunnel` is unchanged (R4). The production API gets a paused keyword monitor on
  `/health`, switched on by its key in `site_monitors_enabled` (R7). A precondition fails the plan when
  monitors would pass the free 10 (R8).
- **CI**: `changed-roots.sh` plans every root that reads `products.yaml` when it changes, so one entry
  posts both plans (R2).
- **Docs**: runbook `api-down` and `product-add`; contracts for fabrica and pons (R10).

PRs: 1 global, 2 prod, later 3 prod (switch-on). Cost 0 USD; 7 of 10 free monitors, room for 3 more
products.

## Technical Context

**Language/Version**: Terraform `~> 1.15.0` (`.terraform-version` 1.15.5); HCL; YAML for the
products file (`yamldecode`). Bash for `changed-roots.sh`.

**Primary Dependencies**: `cloudflare/cloudflare ~> 5.30` (pinned in both stacks; Pages resources
need ≥ 5.28.1, spec 008 R6) and `BetterStackHQ/better-uptime ~> 0.22` in prod. No new provider, no
lock file change.

**Storage**: `oci` backend, keys `stacks/global/terraform.tfstate` and `stacks/prod/terraform.tfstate`.

**Testing**: `terraform test`, plan only, mocked providers (R11): `modules/products`, `modules/pages`
(from the WIP branch), `stacks/global`, `stacks/prod`, with fixture products files; Bash test for
`changed-roots.sh`. Real proofs in `docs/proofs/0016-product-addresses.md` ([quickstart.md](./quickstart.md)).

**Target Platform**: Cloudflare (zone appliedintelligent.com, Pages, the `prod-app` tunnel) and
Better Stack (the same team as specs 004 and 014).

**Project Type**: Infrastructure-as-code. Two new modules (one pure, one reused from a WIP branch),
two roots changed, one CI script and one workflow line.

**Performance Goals**: Monitor every 3 minutes; email within 10 minutes of an API failure (SC-004).

**Constraints**:
- 0 USD; monitor budget enforced in the plan.
- No change to existing records, routes, Access applications or monitors (SC-003).
- No destroy or replace anywhere.
- Not server-level, so no uat run.
- No `-target`, no `terraform state` subcommands.

**Scale/Scope**:
- global: +2 projects, +2 domains, +2 records per product; one variable, one output.
- prod: +2 tunnel records, +1 monitor per product, 1 tunnel configuration in place; three variables,
  one output.
- Adding a product later: one YAML line.

No open NEEDS CLARIFICATION. Verified at the apply, each with a fallback: V1 (Pages re-plan empty),
V2 (does attaching the domain create the CNAME), and spec 014's V1 (keyword monitor on a 503).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design: PASS, with one recorded
exception (X).*

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Only in code (I) | PASS | Projects, domains, records, routes and the monitor are code; the products file is code. Hand-made records at the names fail global's guard; a deleted project shows in plan and weekly drift. |
| 2 | Free, cost stated (II) | PASS | Pages, proxied records, tunnel routes and Universal SSL are free; monitors 7 of 10 with a failing precondition past 10. **0 USD**. No compute change. |
| 3 | Zero public exposure (III) | PASS | No IP, NSG or security list change; API addresses only through the tunnel. They are public hostnames by design (the product's API; it authenticates through the shared login), as `auth` is, so no Access is required. |
| 4 | Isolation (IV) | PASS | Neither stack reads the other's state for this; both read a file in the repository. uat and dev untouched. |
| 5 | Modular (V) | PASS | Resources in `modules/pages`, `modules/tunnel`, `modules/uptime-monitor`; naming logic in `modules/products`. All new variables typed, described, validated. READMEs by terraform-docs. Servers list unchanged. |
| 6 | Change safety (VI) | PASS | Additions plus one tunnel configuration in place. Projects and domains guarded by `allow-destroy`; prod's guard covers routes. Rollback: revert PR 2, then PR 1 (PR 1's revert destroys the projects and needs the label, stating why). Not server-level. |
| 7 | Secrets, least privilege (VII) | PASS | No new credential. fabrica uses the existing Pages token (account-wide, accepted gap from spec 008 Q3). |
| 8 | Boundaries (VIII) | PASS | terra rents names, projects, routes and the monitor. The API, its health page, the web app and Caddy's dispatch are fabrica's and pons's (contract). |
| 9 | Portability (IX) | PASS | Static files uploaded to a host; a plain HTTPS health URL. Moving the web app off Pages changes terra only. |
| 10 | Observable (X) | **EXCEPTION** | The production API gets its monitor in the same change (CRITICAL, runbook `api-down`, tag marker). Staging API and both web app hostnames get none: recorded below (spec Q2, R9). The tunnel's down-alert already covers `app`. |
| 11 | Simplicity (XI) | PASS | Problem: every product needs four addresses and copying blocks per product invites drift. One file, one pure module, existing modules reused. |

## Project Structure

### Documentation (this feature)

```text
specs/016-product-addresses/
├── spec.md
├── plan.md                  # this file
├── research.md              # R1–R13, V1–V2
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── stacks.md            # products file, module interfaces, wiring, expected plans, runbook
│   └── handover.md          # F1–F5, P1–P4: docs/fabrica/ and docs/pons/product-addresses.md
├── checklists/requirements.md
└── tasks.md                 # /speckit-tasks
```

### Source Code (repository root)

```text
stacks/products.yaml                         # PR 1, new: lumen: {} with budget and exception comment
modules/products/                            # PR 1, new: variables, outputs, README, tests
modules/pages/                               # PR 1, from 008-global-sites-wip: main, variables, outputs, README, tests
stacks/global/                               # PR 1
├── products.tf                              # new: module.products, module.web_apps, CNAMEs, clash precondition
├── domains.tf                               # owned_elsewhere ∪ API names; generated_records ∪ web app CNAMEs
├── alert-mail.tf                            # generated_records moves to domains.tf
├── variables.tf, outputs.tf                 # products_file; web_apps
├── README.md
└── tests/global.tftest.hcl, tests/fixtures/products-two.yaml
scripts/changed-roots.sh                     # PR 1: roots reading products.yaml
scripts/tests/changed-roots.test.sh          # PR 1, new
.github/workflows/plan.yml                   # PR 1: guard pattern += cloudflare_pages_domain

stacks/prod/                                 # PR 2
├── products.tf                              # new: module.products, product_server
├── main.tf                                  # tunnel["app"] routes += api_routes; site_checks += api_monitors
├── variables.tf                             # products_file, betterstack_free_monitors, betterstack_monitors_elsewhere
├── outputs.tf                               # product_apis + preconditions (server, clashes, budget)
├── README.md
└── tests/prod.tftest.hcl, tests/fixtures/products-*.yaml
docs/runbook.md                              # PR 2: api-down, product-add
docs/fabrica/product-addresses.md, docs/pons/product-addresses.md   # PR 2 (contracts/handover.md)
docs/proofs/0016-product-addresses.md        # PR 2 template; owner fills in
CLAUDE.md, terra Infrastructure Repository Build Guide.md           # PR 2

stacks/prod/variables.tf                     # PR 3, later: site_monitors_enabled += lumen-api = true
```

**Structure Decision**: global first: the projects exist and the API names are accepted before prod
creates them. Prod not reading the file in PR 1 keeps PR 1's plan to global alone.

## Complexity Tracking

| Item | Why needed | Simpler alternative rejected because |
|---|---|---|
| **Constitution X exception**: a product's staging API and both web app hostnames get no Better Stack monitor | Spec Q2 (owner, 2026-12-15). Staging is not customer-facing; the web apps are served by Cloudflare's edge, not our servers; four monitors per product would cap the free plan at one product. **Ends** when the monitoring plan is paid, a web app moves onto our servers, or a staging address becomes customer-facing (R9). | Monitoring all four: one product per free plan. |
| A shared products file read by two roots | One entry must drive two stacks and show both plans before any apply (R1). | Global list + remote state: no prod plan until global is applied, so no trial plan. |
| A module with no resources (`modules/products`) | Validation and derivation must be identical in both stacks. | Duplicated locals in two stacks would drift apart. |
| The API addresses are public | They are the product's API; clients authenticate through the shared login (`auth`). Constitution III asks Access only on non-public names. | Access in front would block every client. |
