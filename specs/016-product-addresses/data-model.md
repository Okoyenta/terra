# Data Model: Product Addresses

## Product entry (`stacks/products.yaml`)

The only place a product is added (FR-001). Read by global and prod through `modules/products`.

| Field | Type | Required | Rule |
|---|---|---|---|
| key | string | yes | Product name `<p>`: `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`, 2–30 characters, not ending in `-api` or `-staging` (research R3). |
| `api_health.path` | string | no | Default `/health`; must start with `/`. |
| `api_health.keyword` | string | no | Default `"status":"ok"`; must not be empty. |

An empty entry (`lumen: {}`) takes all defaults. The file's top comment states the monitor budget and
the constitution X exception (research R8, R9).

```yaml
# (comment: budget and exception, research R8/R9)
lumen: {}
```

## Derived names (`modules/products` outputs)

For zone `appliedintelligent.com`; one row per product.

| Output | Shape | Used by |
|---|---|---|
| `web_apps` | `{ "<p>" = { hostname = "<p>.<zone>" }, "<p>-staging" = { hostname = "<p>-staging.<zone>" } }` | global → `modules/pages` `sites` |
| `api_routes` | `{ "<p>-api" = { service = "http://localhost:80", access = "public" }, "<p>-api-staging" = {…} }` | prod → `module.tunnel["app"]` `routes` |
| `api_hostnames` | set of `<p>-api.<zone>`, `<p>-api-staging.<zone>` | global → `records_owned_elsewhere` (`prod`) |
| `api_monitors` | `{ "<p>-api.<zone>" = { path, keyword, runbook_entry = "api-down" } }` | prod → `local.site_checks` (role `app` added in prod) |
| `labels` | list of every derived label | collision preconditions in both stacks |
| `products` | `{ "<p>" = { web = {production, staging}, api = {production, staging} } }` hostnames | stack outputs |

Validation: derived labels are distinct across products (a precondition in the module).

## Web app project (global, `modules/pages`)

| Attribute | Value |
|---|---|
| name | `<p>` or `<p>-staging` |
| production_branch | `main` |
| source | none (Direct Upload) |
| custom domain | `<p>.<zone>` / `<p>-staging.<zone>` |
| DNS record | proxied CNAME ⇒ the project's real `subdomain` (`*.pages.dev`, maybe suffixed) |
| Protection | global `allow-destroy` guard on `cloudflare_pages_(project|domain)` |

## API route (prod, `modules/tunnel` on `app`)

| Attribute | Value |
|---|---|
| hostname | `<p>-api.<zone>`, `<p>-api-staging.<zone>` |
| service | `http://localhost:80` (Caddy; pons dispatches by name) |
| access | `public` (no Access application) |
| DNS record | proxied CNAME ⇒ the `prod-app` tunnel, created by the tunnel module |
| Rule | label must not equal any server route or `ssh-<role>` label (precondition) |

## API monitor (prod, `modules/uptime-monitor`)

| Attribute | Value |
|---|---|
| key | `<p>-api.<zone>` (production only) |
| URL | `https://<p>-api.<zone><path>` |
| type | keyword, expects `keyword` |
| frequency | 180 s, email to the owner |
| name | `CRITICAL api-down <host> managed_by=terra env=prod stack=prod role=app` |
| switch | `site_monitors_enabled["<p>-api.<zone>"]`, missing = paused |

State: **paused** (first apply) → **on** (PR sets the switch after the health page is proved by hand)
→ **alerting** when the check fails → **on** when it passes again. Retiring the product removes it.

## Monitor budget (prod)

| Variable | Default | Meaning |
|---|---|---|
| `betterstack_free_monitors` | 10 | Better Stack free plan's monitors |
| `betterstack_monitors_elsewhere` | 3 | Monitors prod cannot see: reserved for the company site and two blogs (spec 008 PR 2b) |

Rule: `length(site_checks) + betterstack_monitors_elsewhere <= betterstack_free_monitors`. Today
4 + 3 = 7: three more products fit.

## Product lifecycle

**add** (one entry, one PR, global then prod applies) → **API live** (switch-on PR) → **retired**
(entry removed; PR needs `allow-destroy`; projects, domains, records, routes and monitor removed).
