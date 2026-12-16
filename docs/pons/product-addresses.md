# Product addresses: what terra gives pons

Spec 016 (`specs/016-product-addresses`). Changing this is a linked change in both repositories. terra
provides the API addresses on the `app` tunnel; everything that runs behind them is pons's (Caddy) and
fabrica's (the API). The web apps are served by Cloudflare Pages and need nothing from pons.

## What terra provides

Per product `<p>` in `stacks/products.yaml` (first product: `lumen`), read from prod's output
`product_apis`:

| Address | Reaches |
|---|---|
| `https://<p>-api.appliedintelligent.com` | `app`'s Caddy on `localhost:80`, through the `prod-app` tunnel, open to anyone |
| `https://<p>-api-staging.appliedintelligent.com` | the same Caddy |

An outside monitor (paused until switched on) requests `https://<p>-api.appliedintelligent.com/health`
and expects a success containing `"status":"ok"` (`product_apis.<p>.monitor`).

## What pons must do

| # | Contract |
|---|---|
| P1 | Caddy on `app` dispatches `<p>-api.appliedintelligent.com` to the product's production Compose project and `<p>-api-staging.appliedintelligent.com` to its staging Compose project. |
| P2 | Caddy publishes the API's health page on the production API name unchanged (same status, same body). |
| P3 | Nothing else is needed: terra changes no server, network rule or tunnel other than adding the two names. Requests arrive from `cloudflared` on the server, with the client's address in `Cf-Connecting-Ip`. |
| P4 | **Linked change**: if `product_apis` changes shape, pons changes with it. Adding a product only adds keys. |
