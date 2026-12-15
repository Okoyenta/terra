# Contract: global and prod changes (spec 014)

## PR 1: global, "Let prod own the auth and auth-admin names (no live change)"

- `stacks/global/domain_appliedintelligent_com.tf`, `records_owned_elsewhere`, gains:
  - `"auth.appliedintelligent.com" = "prod"`
  - `"auth-admin.appliedintelligent.com" = "prod"`
- `stacks/global/tests/global.tftest.hcl` lists the same two names.
- **Plan**: no resource added, changed or destroyed.
- **Apply**: needed only so that state and drift agree. After it, the weekly drift check stays empty.

## PR 2: prod, "Add the auth and auth-admin addresses on the app tunnel and a paused sign-in monitor (no spend)"

### Inputs

| Name | Change |
|---|---|
| `servers` | Route type gains optional `monitor { path, keyword, runbook_entry }`, with a validation that it is used only on public routes. `app.routes` gains `auth` and `auth-admin` (data-model.md). |
| `sites_monitored` | **Removed** |
| `site_monitors_enabled` | **New.** `map(bool)`, default `{}`, keyed by full hostname |

### Module `uptime-monitor` interface

| Input | Before | After |
|---|---|---|
| `hostnames` | `map(string)`: host → role | `map(object({ role, path = "/", keyword = null, runbook_entry = "site-down" }))` |
| `enabled` | `bool` | `map(bool)`, validated against `hostnames`' keys |
| `runbook_entry` | module-wide | removed; per hostname |
| `severity`, `tags` | — | unchanged |

- Outputs `monitor_ids` and `paused` are unchanged. New output `checks`: hostname → url,
  monitor_type, required_keyword and name (for stack tests).
- prod's `site_monitors_enabled` validates its keys against the monitored hostnames as well
  (research R5).
- The README is regenerated.

### Expected prod plan

- **Add**:
  - 2 `cloudflare_dns_record` (`auth`, `auth-admin`) in `module.tunnel["app"]`.
  - 1 `cloudflare_zero_trust_access_application` (`prod-app-auth-admin`).
  - 1 `betteruptime_monitor` (`auth.appliedintelligent.com`, paused).
- **Change in place**: 1 `cloudflare_zero_trust_tunnel_cloudflared_config` (`app`): its ingress gains
  two rules, still ending in `http_status:404`.
- **Destroy or replace**: 0. No `allow-destroy` label.
- **Unchanged**: the apex and staging monitors, all other DNS records, the tunnels' tokens, the
  servers.

### Outputs

No output pons depends on changes.

## PR 3: prod, later, "Switch on the sign-in monitor"

`site_monitors_enabled = { "auth.appliedintelligent.com" = true }`. The plan shows one monitor
changed in place.

## Runbook entries

### `sign-in-down` (new, CRITICAL)

- **Means**: the readiness page on `auth` lacked `"UP"`. Keycloak is down, Keycloak cannot reach its
  database, Caddy does not publish the page, or the server or tunnel is down.
- **First checks**:
  1. Open `https://auth.appliedintelligent.com/health/ready`.
  2. A Cloudflare 502 or 1033 points to `tunnel-down` or `server-down` for `app`. A 503 with
     `"DOWN"` points to Keycloak or its database (pons; MySQL or PostgreSQL alarms). A 404 means
     Caddy's route is missing (pons).
- **Switch-on**: when to switch the monitor on, and that the page must show `"UP"` first.

### `site-down` (updated)

Each address is switched on by its own key in `site_monitors_enabled`.
