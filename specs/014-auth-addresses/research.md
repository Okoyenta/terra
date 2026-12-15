# Research: Login Addresses (spec 014)

The spec has no open NEEDS CLARIFICATION (Q1 answered 2026-12-15: option A). These are the design
decisions behind the plan, and the two items checked at the apply.

## R1. Both names are routes in `app`'s entry; the tunnel module is reused unchanged

- **Decision**: Add two routes to `servers.app.routes` in `stacks/prod/servers.tf`:
  - `auth`: `http://localhost:80`, access `public`.
  - `auth-admin`: `http://localhost:80`, access `people`.
- **Rationale**:
  - `modules/tunnel` already builds, from each route, the DNS name (CNAME to the tunnel, proxied), the
    tunnel ingress rule and, for any route that is not `public`, an Access application.
  - For `people` that application has only the owner-email policy (`modules/tunnel/access.tf`), so CI's
    service token is refused, which is FR-002.
  - Both routes go to Caddy on port 80, as the apex and staging do. Caddy dispatches by name to Keycloak;
    Keycloak's port is pons's business (constitution VIII).
- **Alternatives considered**:
  - A path rule in the tunnel to protect `/admin` on `auth`. Rejected: Access works per hostname, and
    Access on `auth` would block sign-in for every user.
  - Routing straight to Keycloak's port. Rejected: that ties terra to software inside the server.
  - The name `admin` instead of `auth-admin`. Rejected: it says less, and keeps the pair apart
    (brainstorm 14).

## R2. Global accepts the two names as prod's; the zone otherwise untouched

- **Decision**: Add `"auth.appliedintelligent.com" = "prod"` and
  `"auth-admin.appliedintelligent.com" = "prod"` to `records_owned_elsewhere` in
  `stacks/global/domain_appliedintelligent_com.tf`, with the matching lines in
  `stacks/global/tests/global.tftest.hcl`. This ships as its own PR, before prod.
- **Rationale**:
  - Global's guard fails every plan and drift check on a live record it does not know.
  - Listing the names lets prod's tunnel CNAMEs stand, and still rejects anything else at those names.
  - The global plan is empty of resource changes. This is the same pattern as spec 004 (#26) and spec
    010 PR 2 (#60).
- **Alternatives considered**: Creating the records in global. Rejected: the tunnel id is prod's, and
  nothing reads from prod (constitution IV).

## R3. The sign-in monitor checks Keycloak's readiness page for a keyword

- **Decision**:
  - **Check**: `https://auth.appliedintelligent.com/health/ready` with `monitor_type = "keyword"` and
    `required_keyword = "\"UP\""` (the JSON string `"UP"`, quotes included).
  - **Timing**: every 180 s, the same as the other site monitors.
  - **Alert**: severity CRITICAL, runbook entry `sign-in-down`.
- **Rationale**:
  - Option A: the page reports success only when Keycloak and its database work. Keycloak's
    `/health/ready` answers 200 with a top-level `"status": "UP"` when ready, and 503 with `"DOWN"`
    when not. Its database check is the readiness check.
  - The quoted `"UP"` occurs only as a status value. The checks' names contain no `"UP"`.
  - The contract requires every check listed on that page to be one sign-in needs. So when Keycloak is
    not ready, no check reads `"UP"`, and the keyword is absent.
  - The monitor also fails when the server is off, when the tunnel is down, and when Keycloak is
    stopped: then Caddy returns 502 with no `"UP"`.
- **Keycloak specifics**:
  - Keycloak serves health on its management port 9000, not on its public port, so pons must publish
    exactly this one path on `auth` through Caddy. That is contract item C3.
  - The page reveals only up or down; `/metrics` and the other management paths stay unpublished.
- **Alternatives considered**:
  - `expected_status_code` [200]. Robust, but the owner chose a text check. It is kept as the fallback
    if V1 shows a problem.
  - The OIDC discovery document (option B). Rejected: it stays green while the database is down.
  - The login page text (option C). Rejected: it breaks with any wording or theme change.

## R4. The monitor module takes per-address settings; existing monitors stay byte-identical

- **Decision**: In `modules/uptime-monitor`, `hostnames` becomes:

  ```hcl
  map(object({
    role          = string
    path          = optional(string, "/")
    keyword       = optional(string)
    runbook_entry = optional(string, "site-down")
  }))
  ```

  - A monitor with a `keyword` is `keyword` type.
  - A monitor without one stays `status` type with `url = https://<host>/`, the same name format and
    the same frequency. The apex and staging monitors therefore plan with no change.
  - The module-wide `runbook_entry` variable goes; each entry now carries its own.
- **Where the settings live**: the per-address check settings sit on the route, in an optional
  `monitor` attribute of `servers.<role>.routes.<label>` (`path`, `keyword`, `runbook_entry`). Prod
  derives the monitored hostnames from the public routes, as before (constitution V: the servers list
  is the single place). `modules/tunnel`'s object type drops the extra attribute, so the tunnel module
  does not change.
- **Alternatives considered**:
  - A separate prod variable of checks keyed by hostname. Rejected: a second list to keep in step with
    the routes.
  - A second module call just for `auth`. Rejected: it duplicates the switch logic.

## R5. One switch per address, validated against the monitored addresses

- **Decision**:
  - **Prod**: `sites_monitored` (bool) is replaced by `site_monitors_enabled`, a `map(bool)` keyed by
    full hostname, default `{}`. An address absent from the map is off.
  - **Module**: `enabled` becomes the same `map(bool)`. A validation that also reads `var.hostnames`
    (allowed since Terraform 1.9; the repo requires ≥ 1.12) fails the plan and names any key that is
    not monitored.
- **Rationale**:
  - Each address is switched on by itself in a one-line PR, and a misspelt key fails instead of being
    dropped silently (the spec 013 lesson).
  - The validation sits in the module because the monitored hostnames are only known there. A
    prod-level validation could not see the zone name, which is a local.
- **Changed at implementation**: `terraform test` cannot name a module's variable in
  `expect_failures`, so prod's `site_monitors_enabled` also carries the key validation, against
  `local.site_checks` (cross-object validation, Terraform ≥ 1.9). The module keeps its own as a
  second guard. The module also gained an output `checks` (url, type, keyword, name per hostname) so
  prod's tests can assert the sign-in monitor's settings.
- **Alternatives considered**:
  - An object with optional attributes. Rejected: it silently drops misspelt keys (spec 013).
  - Keeping the bool and adding an exceptions list. Rejected: two switches for one idea.

## R6. Replacing the shared switch changes no live monitor

- **Decision**: The prod PR's plan must show zero changes to `module.site_monitors.betteruptime_monitor`
  for the apex and staging. FR-009 is checked in the PR's plan review.
- **Rationale**:
  - `sites_monitored` defaults to `false`, and proof 0004 records both monitors as paused. A default
    `{}` therefore keeps them paused.
  - If the owner's CI settings ever set `sites_monitored`, the plan would show an unpause → pause on
    them. The fix is then to set their keys in `site_monitors_enabled` to the same value, not to
    accept the change.
  - A leftover `TF_VAR_sites_monitored` is ignored by Terraform once the variable is gone. The PR asks
    the owner to delete it if it exists.
- **Alternatives considered**: `moved` blocks. Not needed: the resource addresses (keyed by hostname)
  do not change.

## R7. Runbook, contract, tests and PRs

- **Runbook**: new entry `sign-in-down`, and `site-down` updated for the per-address switch.
- **Contract**: `docs/pons/auth-addresses.md`, the handover to pons brief 6.
- **Tests**:
  - The module tests cover keyword monitors, the switch map and an unknown key.
  - The prod tests cover:
    - `auth` public with no Access application;
    - `auth-admin` with exactly the people policy;
    - the auth monitor's URL, type, keyword and name;
    - the per-address switches;
    - the apex and staging monitors unchanged;
    - prod owning exactly seven hostnames.
  - The global test covers the two new names.
- **PRs**:
  - **PR 1, global**: "Let prod own the auth and auth-admin names (no live change)".
  - **PR 2, prod**: "Add the auth and auth-admin addresses on the app tunnel and a paused sign-in
    monitor (no spend)".
  - **PR 3, prod, later**: the one-line switch-on, once pons brief 6 serves the readiness page.
- **No uat run**: no server-level change (constitution VI). The routes are remote tunnel configuration
  served by the `cloudflared` already on `app`.

## R8. Cost

0 USD:
- A Cloudflare proxied CNAME and a tunnel ingress rule are free.
- Access is free up to 50 users, and this setup has one.
- Better Stack's free plan has 10 monitors at 3-minute checks; this brings the count to 3.

## Verify at the apply

- **V1. Does a keyword monitor also fail on a non-2xx answer?**
  - The Better Stack docs do not say.
  - The design does not depend on it, because the keyword is absent on every not-ready answer (R3).
  - At the proof, stop Keycloak's database connection or Keycloak itself and confirm an incident
    opens. If one does not, switch the monitor to `expected_status_code` [200] in a follow-up PR.
- **V2. Is the keyword type allowed on the free plan?** **Settled 2026-12-15**: yes, the prod apply (run 49595410006) created it.
  - Expected yes.
  - If the apply is refused, fall back to `expected_status_code` [200], which needs no plan upgrade,
    and record that here.
