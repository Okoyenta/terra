# Contract: handover to fabrica and pons (spec 016)

Published as `docs/fabrica/product-addresses.md` (F rows) and `docs/pons/product-addresses.md`
(P rows). terra provides the addresses, the web app projects and the monitor. fabrica builds the API
and the web app; pons runs the API behind Caddy. Example product: `lumen`.

## Addresses per product `<p>`

| Address | Serves | Reached through |
|---|---|---|
| `https://<p>.appliedintelligent.com` | web app, production | Pages project `<p>` |
| `https://<p>-staging.appliedintelligent.com` | web app, staging | Pages project `<p>-staging` |
| `https://<p>-api.appliedintelligent.com` | API, production | `prod-app` tunnel → `app`'s Caddy on `localhost:80` |
| `https://<p>-api-staging.appliedintelligent.com` | API, staging | same tunnel and Caddy |

All four are public (no Access login) and HTTPS only. Read them from the outputs: global `web_apps`,
prod `product_apis`.

## fabrica

| # | Contract |
|---|---|
| F1 | **Deploy** the web app by upload only, with the existing Pages token (`pages_deploy_token`, already in fabrica's CI secrets): `wrangler pages deploy <dir> --project-name <p> --branch main` for production, `--project-name <p>-staging --branch main` for staging. Never connect a repository to a project. |
| F2 | **Health page**: the production API serves `GET /health` with status 2xx and a body containing `"status":"ok"` only when it can serve requests (its database reachable at least). Otherwise a non-2xx status, without that text. A different path or text is set in the product's entry (`api_health`) in the same release. |
| F3 | **Previews**: a deploy with another `--branch` creates a public preview address under `*.pages.dev`; each project is also public at its own `*.pages.dev` name. Treat staging builds as public; put nothing secret in a web app build. |
| F4 | **Switch-on**: when `https://<p>-api.appliedintelligent.com/health` shows the text, ask terra for the one-line PR `site_monitors_enabled = { …, "<p>-api.appliedintelligent.com" = true }`. |
| F5 | **New product**: ask terra for one entry in `stacks/products.yaml` (runbook `product-add`). Name rules: lower-case letters, digits and hyphens, 2–30 characters, not ending in `-api` or `-staging`. The plan states how many more products the free monitors allow. |

## pons

| # | Contract |
|---|---|
| P1 | Caddy on `app` dispatches `<p>-api.appliedintelligent.com` to the product's production Compose project and `<p>-api-staging.appliedintelligent.com` to its staging Compose project. The names come from prod's `product_apis` output. |
| P2 | Caddy publishes the API's health page (F2) on the production API name, unchanged (same status, same body). |
| P3 | No other route or port is needed: terra changes no server, network rule or tunnel other than adding the two names. |
| P4 | **Linked change**: if `product_apis` changes shape, pons changes with it; adding a product only adds keys. |

terra holds no API configuration, web app content, secret or database (constitution VIII).
