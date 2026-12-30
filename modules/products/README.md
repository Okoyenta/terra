# products

Checks the products list (`stacks/products.yaml`) and derives every name of each product. It has no
resources and no providers; global and prod both call it, so both derive the same names (spec 016
research R1, R3). Per product `<p>` under `zone_name`:

| Output | Names |
|---|---|
| `web_apps` | Pages projects `<p>` and `<p>-staging` with their hostnames (global) |
| `api_routes` | `<p>-api` and `<p>-api-staging`, public, to Caddy on `localhost:80` (prod's `app` tunnel) |
| `api_hostnames` | both API hostnames, accepted by global as prod's |
| `api_monitors` | `<p>-api` only: path (default `/health`), keyword (default `"status":"ok"`), runbook `api-down` |

`products` is typed `any` and its attribute names are validated, because an object type with
optional attributes would silently drop a misspelt one. Names: 2–30 lower-case letters, digits and
single hyphens, starting with a letter, not ending in `-api` or `-staging`, not starting with `site-`
(kept for hosted static sites, spec 017).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| products | The decoded stacks/products.yaml: product name => {} or { api\_health = { path, keyword } } (data-model.md Product entry.key, .api\_health.path, .api\_health.keyword). | `any` | n/a | yes |
| zone\_name | The zone every product address is under, such as appliedintelligent.com (one level below it, so Universal SSL covers it; research R3). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| api\_hostnames | Every API hostname, sorted: accepted by global as prod's (records\_owned\_elsewhere). |
| api\_monitors | Production API hostname => { path, keyword, runbook\_entry }: the outside health check of each product (spec 016 FR-007). Staging and web app addresses get none (FR-017). |
| api\_routes | Tunnel route label => { service, access }: <p>-api and <p>-api-staging, public, to Caddy on localhost:80 (prod's app tunnel). |
| labels | Every derived label (four per product), for the stacks' clash checks. |
| products | Product => { web = { production, staging }, api = { production, staging }, project = { production, staging }, monitor = { url, keyword } }: hostnames and project names for the stacks' handover outputs. |
| web\_apps | Pages project name => { hostname }: <p> and <p>-staging per product (global's modules/pages sites). |
<!-- END_TF_DOCS -->
