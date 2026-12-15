# Contract: handover to pons (spec 014). Published as `docs/pons/auth-addresses.md`

For pons brief 6 (Keycloak). terra provides the addresses. pons provides everything that runs
behind them.

| # | terra provides / pons must do |
|---|---|
| C1 | **terra**: `https://auth.appliedintelligent.com` reaches `app`'s Caddy on `localhost:80`, open to anyone. |
| C2 | **terra**: `https://auth-admin.appliedintelligent.com` reaches the same Caddy. It is behind Cloudflare Access: only the owner's email gets through, and CI is refused. Requests carry a `Cf-Access-Jwt-Assertion` header. |
| C3 | **pons**: on `auth`, publish exactly `/health/ready` from Keycloak's management port (9000), with `health-enabled=true`. Publish no other management path: no `/metrics`, `/health/live` or `/health/started`. |
| C4 | **pons**: every check on that page must be one that sign-in needs, the database connection at least. The text `"UP"` must appear only when Keycloak can sign people in. |
| C5 | **pons**: Keycloak's admin console and admin API must not be usable on `auth` (Caddy refuses `/admin` there). Use them through `auth-admin` only. Keycloak's `hostname-admin` points at `https://auth-admin.appliedintelligent.com`. |
| C6 | **pons**: Keycloak's public hostname is `https://auth.appliedintelligent.com` (the issuer for every product). |
| C7 | **Switch-on**: when `/health/ready` shows `"UP"` through the public address, ask terra for the one-line PR `site_monitors_enabled = { "auth.appliedintelligent.com" = true }`. |
| C8 | **Linked change**: if the path or the text changes, for example after a Keycloak upgrade, the terra monitor must change in the same release. Until it does, the monitor fails. |

terra holds no Keycloak configuration, secret or database (constitution VIII).
