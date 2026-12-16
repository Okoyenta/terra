# Quickstart: validating spec 016

Results go in `docs/proofs/0016-product-addresses.md`. Applies run only in CI, with the owner's
approval. Expected plans: `contracts/stacks.md`.

## Before merge (no cloud credentials)

```bash
pre-commit run --all-files
scripts/run-tests.sh                       # products, pages, global and prod tests pass
bash scripts/tests/changed-roots.test.sh   # products.yaml change => global and prod
```

- **PR 1 (global)**: plan +6 / 0 / 0; nothing else in the zone changes.
- **PR 2 (prod)**: plan +3 / 1 in place / 0; no change to the apex, staging or auth monitors.

## After the applies (owner)

| # | Check | Expected | Spec |
|---|---|---|---|
| P1 | List the zone before PR 1 and after PR 2, then diff | Exactly `lumen`, `lumen-staging` (CNAMEs to `*.pages.dev`) and `lumen-api`, `lumen-api-staging` (CNAMEs to the `app` tunnel) added | SC-003, US6 |
| P2 | `curl -sI https://lumen-api.appliedintelligent.com/` and `…lumen-api-staging…`, ten times each | An answer from Caddy every time (no Cloudflare 502/1033), no Access redirect | SC-001, US1 |
| P3 | `curl -sI http://lumen-api.appliedintelligent.com/` | Redirected to HTTPS | US1 |
| P4 | Deploy a page with marker `PROD-<date>` to `lumen` and `STAGING-<date>` to `lumen-staging` (`wrangler pages deploy … --branch main`, the Pages token) | `https://lumen.appliedintelligent.com` shows only `PROD-…`; `https://lumen-staging.appliedintelligent.com` shows only `STAGING-…` | SC-002, US2 |
| P5 | Pages dashboard (read-only) or API: both projects | Custom domain active, no Git source | US2 |
| P6 | Better Stack: the `lumen-api` monitor | Paused, keyword `"status":"ok"`, URL `…/health`, name `CRITICAL api-down …`; the other three unchanged | US4 |
| P7 | A day with the monitor paused while `/health` fails | No email | SC-004 |
| P8 | Next weekly drift run | Empty for global and prod (research V1) | US3, US6 |

## Trial and guard (draft PR, never merged)

| # | Check | Expected | Spec |
|---|---|---|---|
| P9 | Add `demo: {}` to `stacks/products.yaml` only | Global +6, prod +3 and 1 in place; no other file changed; the prod plan's budget allows it | SC-005, US5 |
| P10 | Same PR: also remove `lumen` | Global plan fails the `allow-destroy` guard naming `lumen` and `lumen-staging` | SC-006, US3 |
| P11 | Close the PR unmerged; link it in the proof | — | FR-015 |

## After fabrica serves the API (owner)

| # | Check | Expected | Spec |
|---|---|---|---|
| P12 | `https://lumen-api.appliedintelligent.com/health` | 2xx with `"status":"ok"` | contract F2 |
| P13 | Merge and apply the switch-on PR | Exactly one monitor changes, in place | US4 |
| P14 | Stop the production API while the server stays up | Email within 10 minutes; resolves after restart | SC-004, US4 |
