# Proof: login addresses (spec 014)

To be recorded by the owner after each apply (tasks T006, T032, T033, T036). Applies run from `main`
through CI. Times are UTC. Checks are in `specs/014-auth-addresses/quickstart.md`.

## Part 1: global accepts the names, prod adds the addresses (PR 1, PR 2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | `apply.yml` root `global` (PR 1) | 0 added, 0 changed, 0 destroyed | Not run: #90's plan on `main` (run 49591968314) showed "No changes", so an apply would have nothing to do. #90 merged as `f573eaf`. It first failed on the alert-mail DKIM record compared in Oracle's form (a spec 012 defect), fixed by #91 (`8e9310d`, plan "No changes") |
| 1 | `apply.yml` root `prod` (PR 2) | 4 added (2 records, 1 Access application, 1 monitor), 1 changed (`app` tunnel configuration), 0 destroyed; apex and staging monitors unchanged; Better Stack accepts the keyword type (research V2) | Run 49595410006 (2026-12-15 ~17:00 UTC, #89 merged as `a7521f3`, approved in `everyday-apply` on the owner's instruction): 4 added (monitor 5428734, records `auth` and `auth-admin`, Access application `prod-app-auth-admin`), 1 changed (the `app` tunnel configuration), 0 destroyed. Better Stack accepted the keyword monitor: **V2 settled** |
| P1 | Zone listed before PR 2 and after it, then diffed | Exactly `auth` and `auth-admin` added, CNAMEs to the `app` tunnel (SC-003) | owner to check |
| P2 | `curl -sI https://auth.appliedintelligent.com/` ×10 | An answer from Caddy each time, no Cloudflare 502/1033, no Access redirect (SC-001) | **Not yet met, as expected** (2026-12-15): 10 of 10 answered Cloudflare `502` with no Access redirect, exactly like `appliedintelligent.com` and `staging` today. The request reaches the `app` tunnel (a tunnel with no route would answer 404, a disconnected one 1033), but nothing listens on `localhost:80` until pons deploys Caddy. Re-check after pons brief 6 |
| P3 | `curl -sI http://auth.appliedintelligent.com/` | Redirected to HTTPS | 2026-12-15: `301` to `https://auth.appliedintelligent.com/` |
| P4 | `https://auth-admin.appliedintelligent.com` in a private window | Access login; the owner gets through; another email is refused (SC-002) | 2026-12-15: without a session, `302` to the team's `cloudflareaccess.com/cdn-cgi/access/login/auth-admin.appliedintelligent.com` (Access login). **Owner to check**: the owner gets through (to the same 502 until Caddy), another email is refused |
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
