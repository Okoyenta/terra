# Contract: products file, modules and expected plans (spec 016)

## `stacks/products.yaml`

Schema and rules: `data-model.md` "Product entry". First content:

```yaml
# One entry per product; the only place a product is added (spec 016, runbook product-add).
# Each entry creates: Pages projects <p> and <p>-staging with their addresses (global), API
# addresses <p>-api and <p>-api-staging on the app tunnel (prod), and one paused monitor of
# <p>-api (prod).
# Monitor budget: Better Stack free plan 10; in use apex, staging, auth (3); reserved for the
# company site and blogs (3); 1 per product. lumen makes 7: room for 3 more products.
# Constitution X exception (spec 016 R9): staging and web app addresses get no monitor; ends
# with a paid monitoring plan, a web app leaving Pages, or staging becoming customer-facing.
lumen: {}
```

## `modules/products` (new, no resources, no providers)

| Input | Type | Description |
|---|---|---|
| `products` | `map(object({ api_health = optional(object({ path = optional(string, "/health"), keyword = optional(string, "\"status\":\"ok\"") }), {}) }))` | The decoded file; validated (names, path, keyword). |
| `zone_name` | `string` | `appliedintelligent.com`. |

Outputs: `web_apps`, `api_routes`, `api_hostnames`, `api_monitors`, `labels`, `products`
(`data-model.md`). README by terraform-docs.

## `modules/pages` (from `008-global-sites-wip`, unchanged)

Contract: `specs/008-r2-backups-pages/contracts/r2-and-pages-modules.md` (on that branch); input
`sites` = `module.products.web_apps`; output `projects` ⇒ `{ name, subdomain, hostname }`.

## Global wiring (PR 1)

| File | Change |
|---|---|
| `variables.tf` | `products_file` (string, default `"../products.yaml"`, must end in `.yaml`). |
| `products.tf` (new) | `module.products`; `module.web_apps` (pages); the CNAME map ⇒ `local.generated_records`; precondition on output `web_apps`: no product label equals an existing record name or a fixed `records_owned_elsewhere` name. |
| `domains.tf` | `records_owned_elsewhere` = zone's list ∪ product API hostnames ⇒ `prod`; `generated_records` merges alert mail and web app records. |
| `outputs.tf` | `web_apps`. |
| `.github/workflows/plan.yml` | guard pattern `cloudflare_r2_bucket|cloudflare_pages_(project|domain)`. |
| `scripts/changed-roots.sh` | a root reading `products.yaml` is affected by its change. |

**Expected global plan (PR 1)**: 6 to add (2 `cloudflare_pages_project`, 2 `cloudflare_pages_domain`,
2 `cloudflare_dns_record` CNAMEs `lumen`, `lumen-staging`), 0 to change, 0 to destroy.

## Prod wiring (PR 2)

| File | Change |
|---|---|
| `variables.tf` | `products_file`; `betterstack_free_monitors` (10); `betterstack_monitors_elsewhere` (3). |
| `products.tf` (new) | `module.products`; `local.product_server = "app"`. |
| `main.tf` | `module.tunnel` routes merge `module.products.api_routes` when `each.key == local.product_server`; `local.site_checks` merges `api_monitors` with `role = local.product_server`. |
| `outputs.tf` | `product_apis` with preconditions: product server exists; no label clashes with a server route or `ssh-<role>`; monitor budget (research R8). |

**Expected prod plan (PR 2)**: 3 to add (2 `cloudflare_dns_record` `lumen-api`, `lumen-api-staging`;
1 `betteruptime_monitor`, paused), 1 to change in place (the `app` tunnel configuration), 0 to
destroy or replace. No change to the apex, staging or auth monitors.

**Expected plans for a second product** (trial, never merged): global +6, prod +3 and 1 in place;
nothing else.

## Runbook entries (PR 2)

- `api-down` (CRITICAL): the production API's health page fails. First checks: the `prod-app` tunnel
  alert, `curl` the health page, pons's Compose project and Caddy; switching on and off.
- `product-add`: add the entry, read both plans, check the budget line, apply global then prod, run
  the product's proofs, switch on the monitor later. Retiring: `allow-destroy` label, why and rollback.
