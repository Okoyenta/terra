# Proof: login addresses (spec 014)

To be recorded by the owner after each apply (tasks T006, T032, T033, T036). Applies run from `main`
through CI. Times are UTC. Checks are in `specs/014-auth-addresses/quickstart.md`.

## Part 1: global accepts the names, prod adds the addresses (PR 1, PR 2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | `apply.yml` root `global` (PR 1) | 0 added, 0 changed, 0 destroyed | owner to check |
| 1 | `apply.yml` root `prod` (PR 2) | 4 added (2 records, 1 Access application, 1 monitor), 1 changed (`app` tunnel configuration), 0 destroyed; apex and staging monitors unchanged; Better Stack accepts the keyword type (research V2) | owner to check |
| P1 | Zone listed before PR 2 and after it, then diffed | Exactly `auth` and `auth-admin` added, CNAMEs to the `app` tunnel (SC-003) | owner to check |
| P2 | `curl -sI https://auth.appliedintelligent.com/` ×10 | An answer from Caddy each time, no Cloudflare 502/1033, no Access redirect (SC-001) | owner to check |
| P3 | `curl -sI http://auth.appliedintelligent.com/` | Redirected to HTTPS | owner to check |
| P4 | `https://auth-admin.appliedintelligent.com` in a private window | Access login; the owner gets through; another email is refused (SC-002) | owner to check |
| P5 | `curl` to `auth-admin` with the `prod-ci` service token headers | 403 from Access | owner to check |
| P6 | Better Stack, the `auth` monitor | Paused; keyword `"UP"`; URL `…/health/ready`; name `CRITICAL sign-in-down …`; apex and staging unchanged and paused | owner to check |
| P7 | A day with the monitor paused while the page fails | No email (SC-004) | owner to check |
| P8 | Next weekly drift run | Empty for global and prod | owner to check |

## Part 2: after pons brief 6 serves Keycloak (PR 3)

| # | Check | Expected | Actual |
|---|---|---|---|
| P9 | `https://auth.appliedintelligent.com/health/ready` | `"UP"` shown | owner to check |
| P10 | `apply.yml` root `prod` (PR 3, switch-on) | 0 added, 1 changed (the `auth` monitor), 0 destroyed (SC-006) | owner to check |
| P11 | Stop Keycloak, or cut its database connection, with the server up | Email within 10 minutes; resolves after a restart (SC-005; research V1) | owner to check |
| P12 | `https://auth.appliedintelligent.com/admin/` | Refused (pons contract C5) | owner to check |
