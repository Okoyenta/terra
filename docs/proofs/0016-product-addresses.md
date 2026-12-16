# Proof: product addresses (spec 016)

To be recorded by the owner after each apply (tasks T021, T031, T039, T040, T043). Applies run from
`main` through CI. Times are UTC. Checks are in `specs/016-product-addresses/quickstart.md`.

## Part 1: global's web apps, prod's API addresses (PR 1, PR 2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | `apply.yml` root `global` (PR 1) | 6 added (2 projects, 2 domains, 2 CNAMEs), 0 changed, 0 destroyed; next global plan empty (research V1); no CNAME conflict (V2) | Run 49680386130 (2026-12-16, #101 merged as `a641ac3`, approved in `everyday-apply` on the owner's instruction): 6 added (projects `lumen`, `lumen-staging`; their domains; records `cname-lumen`, `cname-lumen-staging`), 0 changed, 0 destroyed. Real Pages names `lumen-49p.pages.dev`, `lumen-staging-aqu.pages.dev` (suffixed, research R5). **V2 settled**: attaching the domains created no record of their own, the CNAMEs were created without conflict. V1 (next global plan empty): owner to check at the next plan or drift run |
| 1 | `apply.yml` root `prod` (PR 2) | 3 added (2 records, 1 paused monitor), 1 changed (`app` tunnel configuration), 0 destroyed; apex, staging and auth monitors unchanged | Run 49737536752 (2026-12-16, #102 merged as `e122538`, approved in `everyday-apply` on the owner's instruction): 3 added (monitor 5431339, records `lumen-api`, `lumen-api-staging`), 1 changed (the `app` tunnel configuration), 0 destroyed |
| P1 | Zone listed before PR 1 and after PR 2, then diffed | Exactly `lumen`, `lumen-staging` (CNAMEs to `*.pages.dev`) and `lumen-api`, `lumen-api-staging` (CNAMEs to the `app` tunnel) added (SC-003) | owner to check |
| P2 | `curl -sI https://lumen-api.appliedintelligent.com/` and `…lumen-api-staging…`, ×10 each | An answer from Caddy each time, no Access redirect (SC-001). Until pons deploys Caddy, a Cloudflare 502 like the apex's (the tunnel is reached, nothing listens on port 80) | **Not yet met, as expected** (2026-12-16): 10 of 10 `502` on each, no Access redirect, exactly like `appliedintelligent.com` today. Re-check after pons routes the names |
| P3 | `curl -sI http://lumen-api.appliedintelligent.com/` | Redirected to HTTPS | 2026-12-16: `301` to `https://lumen-api.appliedintelligent.com/` |
| P4 | Test pages `PROD-<date>` to `lumen` and `STAGING-<date>` to `lumen-staging` (`wrangler pages deploy … --branch main`) | Each marker only at its own address (SC-002) | owner to check. Before any deploy (2026-12-16) both addresses and both `*.pages.dev` names answer `522`, what Pages serves for a project with no deployment |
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
