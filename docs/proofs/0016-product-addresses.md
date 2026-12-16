# Proof: product addresses (spec 016)

To be recorded by the owner after each apply (tasks T021, T031, T039, T040, T043). Applies run from
`main` through CI. Times are UTC. Checks are in `specs/016-product-addresses/quickstart.md`.

## Part 1: global's web apps, prod's API addresses (PR 1, PR 2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | `apply.yml` root `global` (PR 1) | 6 added (2 projects, 2 domains, 2 CNAMEs), 0 changed, 0 destroyed; next global plan empty (research V1); no CNAME conflict (V2) | owner to check |
| 1 | `apply.yml` root `prod` (PR 2) | 3 added (2 records, 1 paused monitor), 1 changed (`app` tunnel configuration), 0 destroyed; apex, staging and auth monitors unchanged | owner to check |
| P1 | Zone listed before PR 1 and after PR 2, then diffed | Exactly `lumen`, `lumen-staging` (CNAMEs to `*.pages.dev`) and `lumen-api`, `lumen-api-staging` (CNAMEs to the `app` tunnel) added (SC-003) | owner to check |
| P2 | `curl -sI https://lumen-api.appliedintelligent.com/` and `…lumen-api-staging…`, ×10 each | An answer from Caddy each time, no Access redirect (SC-001). Until pons deploys Caddy, a Cloudflare 502 like the apex's (the tunnel is reached, nothing listens on port 80) | owner to check |
| P3 | `curl -sI http://lumen-api.appliedintelligent.com/` | Redirected to HTTPS | owner to check |
| P4 | Test pages `PROD-<date>` to `lumen` and `STAGING-<date>` to `lumen-staging` (`wrangler pages deploy … --branch main`) | Each marker only at its own address (SC-002) | owner to check |
| P5 | Both projects (dashboard read-only or API) | Custom domain active, no Git source | owner to check |
| P6 | Better Stack, the `lumen-api` monitor | Paused; keyword `"status":"ok"`; URL `…/health`; name `CRITICAL api-down …`; the other three unchanged | owner to check |
| P7 | A day with the monitor paused while `/health` fails | No email (SC-004) | owner to check |
| P8 | Next weekly drift run | Empty for global and prod | owner to check |

## Part 2: trial and guard (draft PR, never merged)

| # | Check | Expected | Actual |
|---|---|---|---|
| P9 | Draft PR adding only `demo: {}` to `stacks/products.yaml` | Global 6/0/0, prod 3/1/0, no other file changed (SC-005) | owner to check |
| P10 | Same PR, also removing `lumen` | Global plan fails the `allow-destroy` guard naming `lumen` and `lumen-staging` (SC-006) | owner to check |
| P11 | PR closed unmerged; link here | — | owner to check |

## Part 3: switch-on (PR 3, after fabrica serves `/health`)

| # | Check | Expected | Actual |
|---|---|---|---|
| P12 | `https://lumen-api.appliedintelligent.com/health` | 2xx with `"status":"ok"` | owner to check |
| P13 | Apply the switch-on PR | Exactly one monitor changed, in place | owner to check |
| P14 | Stop the production API while the server stays up | Email within 10 minutes; resolves after restart (spec 014 V1 applies) | owner to check |
