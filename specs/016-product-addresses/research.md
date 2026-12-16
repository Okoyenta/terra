# Research: Product Addresses

Decisions for spec 016. Each has a decision, its rationale and the alternatives rejected. Items marked
**verify** are checked at the first apply, each with a fallback.

## R1 — One products list, read by both stacks from a shared file

**Decision**: the products list is `stacks/products.yaml`, a commented YAML file. Both global and prod
read it with `yamldecode(file(var.products_file))` (default `"../products.yaml"`) and pass it to a new
resource-less module, `modules/products`, which validates every entry and derives every name. Each
stack then wires the derived maps into the modules it already uses.

**Rationale**:

- Global owns Pages and the zone; prod owns the tunnel routes and the monitors. One entry must drive
  both (FR-001).
- Prod reads global only through `terraform_remote_state`, which holds *applied* values. A list kept
  in global would reach prod only after global's apply, so a PR adding a product could not show
  prod's plan, and the trial plan (FR-015, SC-005) would be impossible.
- A file in the repository is code, not state: constitution IV's one-way rule is about reading other
  stacks' state, and neither stack reads the other's here.
- YAML keeps comments, so the monitor limit and the constitution X exception sit beside the list
  (FR-010, FR-017). JSON would not.
- `products_file` is a variable only so tests can point at fixtures (R11); CI never sets it.

**Alternatives rejected**:

- *List in global, prod reads remote state*: no prod plan before global's apply (above).
- *List in prod, global reads prod*: forbidden (constitution IV).
- *The list inside a module's locals*: data in `modules/` mixes catalogue and code, and every module
  test would read the live list.
- *Two copies of the list with a test comparing them*: two entries per product, against the spec.

## R2 — CI plans both stacks when the products file changes

**Decision**: `scripts/changed-roots.sh` treats a root as affected when a changed file is a shared
file that root reads: it greps each root's `.tf` files for `products.yaml` (like `modules_of` greps
module sources). A change to `stacks/products.yaml` therefore plans global and prod. A new
`scripts/tests/changed-roots.test.sh` covers it.

**Rationale**: today the script only maps `stacks/<root>/` and `modules/<name>/` to roots; the
shared file is in neither and would post no plan, breaking constitution VI.

**Alternative rejected**: hard-coding `stacks/products.yaml → global, prod` in the script: the grep
stays right if a third stack ever reads the file.

## R3 — Names derived from one product name

**Decision** (spec Clarifications Q1): for product `<p>` in zone `appliedintelligent.com`:

| Address | Label | Served by |
|---|---|---|
| Web app, production | `<p>` | Pages project `<p>` |
| Web app, staging | `<p>-staging` | Pages project `<p>-staging` |
| API, production | `<p>-api` | `app` tunnel → Caddy `localhost:80` |
| API, staging | `<p>-api-staging` | `app` tunnel → Caddy `localhost:80` |

`modules/products` validates each name: `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`, 2–30 characters, not ending
in `-api` or `-staging` (so `x-api` cannot collide with the API of `x`). 30 keeps the longest label
(`<p>-api-staging`, 42) under DNS's 63 and the project name under Pages' 58. Every label is one level
under the zone, so Universal SSL covers it at no cost (a second level would need Advanced Certificate
Manager, a paid add-on).

A rename is a retire plus add (spec Assumptions); the deletion guard (R6) makes that deliberate.

## R4 — API routes join the `app` tunnel; clashes fail

**Decision**: prod merges `module.products.api_routes` (label ⇒ `{ service = "http://localhost:80",
access = "public" }`, two per product) into `module.tunnel["app"]`'s routes, beside the server's own
routes and `ssh-app`. `modules/tunnel` is unchanged: it already derives the DNS record and ingress
rule per route and creates no Access application for `public` (spec 014 R1). The server that serves
products is fixed to `app` in a prod local, with a precondition that it is in `var.servers`.

`merge()` would silently let a product label overwrite a server route of the same name, so a
precondition on prod's `product_apis` output fails the plan and names any product label that is also
a route or `ssh-<role>` label of any server.

Global adds each product's two API hostnames to the zone's `records_owned_elsewhere` as `prod`, merged
in `domains.tf` with the zone's fixed list, so global's guard accepts the tunnel CNAMEs prod creates
(FR-005) and still refuses any other record there.

**Alternative rejected**: putting product routes in `var.servers` — a variable default cannot read the
products file, and per-product entries there would be a second place to edit.

## R5 — Web app projects reuse the Pages module from spec 008's sites half

**Decision**: bring `modules/pages` (and its tests and README) from the local branch
`008-global-sites-wip` unchanged; its design and research are spec 008 R6 and R7. Global calls it once
with both projects of every product (`module.web_apps`, sites = `module.products.web_apps`).

- Direct Upload: no `source` block, so no repository connection is possible (US2 scenario 5).
- `production_branch = "main"` for both projects; fabrica deploys each with `--branch main`, so both
  serve their production deployment at their custom domain.
- The `*.pages.dev` name is unique across Cloudflare; `lumen` is likely taken and gets a suffix. The
  record uses the module's `subdomain` output, never the name.
- One proxied CNAME per web app hostname to its `subdomain` joins the zone's records through
  `local.generated_records` (as alert mail's do), so the records-not-in-code guard treats them as
  global's. The domain is attached before its record (the record reads the domain's `name` output),
  avoiding Cloudflare's 522 (spec 008 R7).

Spec 008 PR 2b will call the same module for the company site and blogs.

**verify V1**: the second global plan after the apply is empty (spec 008 R6 drift note). Fallback:
`ignore_changes` on `build_config` and `deployment_configs` only, recorded in Complexity Tracking.

**verify V2**: whether the API also creates the CNAME when the domain is attached (spec 008 R7).
Fallback: the record create fails, the owner adopts it with an `import` block; nothing left by hand.

**Alternative rejected**: one project with a staging branch (`staging.<p>.pages.dev` previews): the
spec requires separate projects, and a preview alias cannot take a custom domain without Workers.

## R6 — Projects cannot be deleted by accident

**Decision**: the existing `allow-destroy` guard in `plan.yml` already fails a global plan that
destroys or replaces a `cloudflare_pages_project` (spec 008 R10). Widen its pattern to
`cloudflare_pages_(project|domain)`: removing a custom domain takes the address down just as surely.
Prod's guard already blocks any destroy, so a retired product's routes are covered too.

A product deleted by hand (for example with fabrica's account-wide Pages token) shows as missing in the
next plan and the weekly drift run (US3 scenario 3).

**Alternative rejected**: `lifecycle { prevent_destroy = true }` in `modules/pages`. It blocks even a
deliberate retirement and the company sites; changing it needs a module edit, not a label, and it
cannot take a variable.

## R7 — One switched-off health monitor per production API

**Decision**: reuse `modules/uptime-monitor` and prod's `module.site_monitors` unchanged. Prod adds
`module.products.api_monitors` to `local.site_checks`:
`<p>-api.appliedintelligent.com ⇒ { role = "app", path, keyword, runbook_entry = "api-down" }`.
Only the production API gets one (spec Clarifications Q2); staging APIs are not public routes of a
server, so `site_checks` never derives a monitor for them.

- Check: Better Stack keyword monitor on `https://<p>-api.appliedintelligent.com<path>`, every
  3 minutes, emailing the owner; name `CRITICAL api-down <host> managed_by=terra env=prod stack=prod
  role=app`.
- Defaults: path `/health`, keyword `"status":"ok"`, overridable per entry (`api_health.path`,
  `api_health.keyword`). The page must answer 2xx with that text only when the API can serve
  (contract F2).
- Switch: the existing `site_monitors_enabled` map, keyed by hostname, default off; a misspelt key
  already fails the plan (spec 014 FR-008). Switching on is one line
  (`"lumen-api.appliedintelligent.com" = true`) in a later PR, which updates one monitor in place.

Spec 014 V1 (does a keyword monitor fail on a 503 that still contains the text?) applies here too, with
the same fallback.

## R8 — The monitor budget fails the plan

**Decision**: prod gains `betterstack_free_monitors` (number, default 10, validated 1–100) and
`betterstack_monitors_elsewhere` (number, default 3, validated ≥ 0): monitors that prod cannot see,
today reserved for the company site and the two blogs (spec 008 PR 2b, planned in global). A
precondition on the `product_apis` output fails when
`length(local.site_checks) + betterstack_monitors_elsewhere > betterstack_free_monitors`, naming both
numbers and the free plan.

Count after this feature: 3 site monitors (apex, staging, auth) + 1 (lumen) + 3 elsewhere = 7 of 10,
so **3 more products** fit; 6 more if the company-site reservation is dropped. The comment at the top
of `stacks/products.yaml` and the runbook entry `product-add` state this.

Heartbeats are a separate free allowance of 10 (spec 013) and are not counted.

**Alternative rejected**: reading Better Stack's account for the live count: the provider has no data
source for it, and a plan must not depend on hand-made monitors.

## R9 — Constitution X exception for staging and Pages addresses

**Decision** (spec Clarifications Q2): staging API, production web app and staging web app addresses
get no outside monitor. Recorded in Complexity Tracking with its reason and its trigger for removal,
as the constitution's Governance requires, and in the comment beside the products list.

- Reason: staging is not customer-facing; the web apps are static files served by Cloudflare's edge,
  not by servers terra runs, and a monitor per address would cap the free plan at one product.
- Trigger for removal: a paid Better Stack plan, or a web app moving off Pages onto our servers, or a
  staging address becoming customer-facing.

## R10 — Handover outputs

**Decision**:

- Global output `web_apps`: product ⇒ `{ production = { project, hostname, pages_dev }, staging = {…} }`.
  fabrica deploys by project name with the existing `pages_deploy_token` (bootstrap); no new credential.
- Prod output `product_apis`: product ⇒ `{ production = <host>, staging = <host>, monitor = { url,
  keyword } }`. pons configures Caddy to dispatch each host to the right Compose project.

Both are new outputs; nothing existing changes, so no linked pons change is needed before merge
(constitution definition of done). Contracts F1–F5 and P1–P4 in `contracts/handover.md` are published as
`docs/fabrica/product-addresses.md` and `docs/pons/product-addresses.md`.

## R11 — Tests

**Decision**, all `terraform test`, plan only, mocked providers, no credentials:

- `modules/products/tests/products.tftest.hcl`: one product derives four labels, two projects, two
  routes, one monitor; defaults and overrides of `api_health`; invalid names, `-api`/`-staging`
  endings, and duplicate derived labels fail.
- `stacks/global/tests/global.tftest.hcl`: with `products_file` pointing at
  `tests/fixtures/products-two.yaml`, two products give four projects, four domains, four CNAMEs and
  four accepted API names; a product name clashing with an existing record fails; no project has a
  `source`.
- `stacks/prod/tests/prod.tftest.hcl`: API routes are public with no Access application; only the
  production API has a monitor, paused by default; a label clashing with a server route fails; with
  `tests/fixtures/products-many.yaml` the budget precondition fails and states the limit.
- `scripts/tests/changed-roots.test.sh`: a change to `stacks/products.yaml` lists global and prod;
  `plan.yml`'s guard pattern includes `cloudflare_pages_domain` (grep test).

## R12 — Proofs

`docs/proofs/0016-product-addresses.md` (filled by the owner; steps in `quickstart.md`):

1. Both API addresses reach `app` (any answer from Caddy, not a Cloudflare 1033/502 origin error).
2. Test pages with distinct markers deployed to `lumen` and `lumen-staging`; each appears only at its
   own address. `scripts/pages-proof.sh` from the 008 WIP branch is adapted to take the project and
   hostname pairs.
3. The monitor is paused after apply; after switch-on, stopping the API emails the owner within
   10 minutes, and the alert resolves on restart.
4. Zone listing before and after differs by exactly the four names.
5. Trial plan: a draft PR (never merged) adds `demo:` to the products file; both posted plans show only
   that product's resources. Link the PR and quote the counts.
6. Deletion guard: on the same draft PR, removing `lumen` fails the global plan.

## R13 — PR order and cost

**PR order**:

1. **global** (`stacks/products.yaml` with `lumen`, `modules/products`, `modules/pages`, global
   wiring, `changed-roots.sh`, guard pattern). Prod does not read the file yet, so only global plans.
   Apply: two projects, two domains, two CNAMEs; the API names accepted.
2. **prod** (wiring, monitor budget, outputs, runbook `api-down` and `product-add`, contracts, proofs
   template, CLAUDE.md and build guide). Apply: two tunnel records, one tunnel configuration in place,
   one paused monitor.
3. **prod, later**: switch on `lumen-api` once fabrica's API serves `/health`.

Not server-level (no image, boot, network or server module change): no uat run.

**Cost**: 0 USD. Pages free (100 projects; Direct Upload uses no builds); proxied records, tunnel
routes and Universal SSL free; 7 of 10 free Better Stack monitors.
