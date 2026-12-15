# Login addresses: what terra gives pons

Spec 014 (`specs/014-auth-addresses`), for pons brief 6 (Keycloak). Changing this is a linked change
in both repositories. terra provides the addresses; everything that runs behind them is pons's.
terra holds no Keycloak configuration, secret or database.

## What terra provides

| # | Address | Reaches | Who may pass |
|---|---|---|---|
| C1 | `https://auth.appliedintelligent.com` | `app`'s Caddy on `localhost:80`, through the `prod-app` tunnel | Anyone: it is the sign-in page of every product |
| C2 | `https://auth-admin.appliedintelligent.com` | The same Caddy | Only the owner's email, after Cloudflare Access (`prod-people`). The CI token is refused. Requests carry `Cf-Access-Jwt-Assertion`. |

Both are plain routes: Caddy must dispatch them by host name to Keycloak.

## What pons must do

| # | Rule |
|---|---|
| C3 | On `auth`, publish exactly `/health/ready` from Keycloak's management port (9000, with `health-enabled=true`). Publish no other management path: no `/metrics`, `/health/live` or `/health/started`. |
| C4 | Every check on that page must be one sign-in needs (the database connection at least), so the text `"UP"` appears only when Keycloak can sign people in. |
| C5 | Keycloak's admin console and admin API must not be usable on `auth`: Caddy refuses `/admin` there. Use them through `auth-admin` only; Keycloak's `hostname-admin` is `https://auth-admin.appliedintelligent.com`. |
| C6 | Keycloak's public hostname is `https://auth.appliedintelligent.com`: the issuer for every product. |

## The outside monitor

Better Stack checks `https://auth.appliedintelligent.com/health/ready` every 3 minutes and alerts
(CRITICAL, runbook `sign-in-down`) when the page does not contain `"UP"`. It starts **paused**.

- **C7 Switch-on**: when `/health/ready` shows `"UP"` through the public address, ask terra for the
  one-line PR `site_monitors_enabled = { "auth.appliedintelligent.com" = true }`.
- **C8 Linked change**: if a Keycloak upgrade changes the path or the text, change the `auth` route's
  `monitor` in terra's `stacks/prod/servers.tf` in the same release. Until then the monitor fails.
