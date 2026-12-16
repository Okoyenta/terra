# Product addresses: what terra gives fabrica

Spec 016 (`specs/016-product-addresses`). Changing this is a linked change in terra and fabrica. terra
provides the addresses, the web app projects and the API monitor; the API, its health page and the web
app's content are fabrica's. terra holds no app configuration, secret or database.

## Addresses per product `<p>` (first product: `lumen`)

| Address | Serves | Reached through |
|---|---|---|
| `https://<p>.appliedintelligent.com` | web app, production | Pages project `<p>` |
| `https://<p>-staging.appliedintelligent.com` | web app, staging | Pages project `<p>-staging` |
| `https://<p>-api.appliedintelligent.com` | API, production | `prod-app` tunnel → `app`'s Caddy on `localhost:80` (pons) |
| `https://<p>-api-staging.appliedintelligent.com` | API, staging | same tunnel and Caddy |

All four are public (no Access login) and HTTPS only. terra's outputs: global `web_apps` (projects,
addresses, `*.pages.dev` names), prod `product_apis` (API names, the monitor's check).

## What fabrica must do

| # | Contract |
|---|---|
| F1 | **Deploy** the web app by upload only, with the Pages token fabrica already holds (bootstrap's `pages_deploy_token`): `wrangler pages deploy <dir> --project-name <p> --branch main` for production, `--project-name <p>-staging --branch main` for staging. Never connect a repository to a project (Direct Upload projects cannot take one). |
| F2 | **Health page**: the production API serves `GET /health` with a 2xx status and a body containing `"status":"ok"` only when it can serve requests (its database reachable at least); otherwise a non-2xx status without that text. A different path or text goes in the product's entry (`api_health`) in `stacks/products.yaml`, in the same release. |
| F3 | **Previews**: a deploy with another `--branch` creates a public preview address under `*.pages.dev`, and each project is also public at its own `*.pages.dev` name. Treat staging builds as public; put nothing secret in a web app build. |
| F4 | **Switch-on**: when `https://<p>-api.appliedintelligent.com/health` shows the text, ask terra for the one-line PR adding `"<p>-api.appliedintelligent.com" = true` to `site_monitors_enabled` ([runbook](../runbook.md#api-down)). |
| F5 | **New product**: ask terra for one entry in `stacks/products.yaml` ([runbook](../runbook.md#product-add)). Names: lower-case letters, digits and single hyphens, 2–30 characters, starting with a letter, not ending in `-api` or `-staging`. The free monitoring plan holds 3 more products after `lumen`. |

The Pages token is account-wide: it can change or delete any Pages project (spec 008, accepted gap).
A project deleted with it shows in terra's next plan and weekly drift run and is recreated by an apply,
without its deployments.
