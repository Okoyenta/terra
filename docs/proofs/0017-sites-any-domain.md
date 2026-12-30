# Proof: sites on any domain (spec 017)

Checks are in `specs/017-sites-any-domain/quickstart.md`. Applies run from `main` through CI. Times are UTC.

## Plans before any live change

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | Tests without cloud credentials | All pass | 2026-12-30: all suites and script tests pass locally for each pull request; CI's checks pass on #119 and #120 |
| 2a | Bootstrap plan (PR 1, #119) | No changes, so the list equals the old secret (V1) | 2026-12-30: 0/0/0/0, "No changes" |
| 2b | Global plan (PR 2, #120) | No changes | 2026-12-30: 0/0/0/0; prod too |
| 2c | Prod plan (PR 3) | 2 added (the wildcard record, `fabrica/sites`), 1 changed (`app`'s tunnel configuration), 0 destroyed | to record |
| 3 | Trial draft PR with a made-up second domain | bootstrap, global and prod selected, one file changed (SC-004); global fails on the import | to record |

## Around the prod apply

Names compared (`scripts/address-baseline.sh`): the apex, `staging`, `auth`, `auth-admin`, `grafana`,
`ssh-app`, `ssh-workers`, `ssh-uat`, `ssh-dev`, `code`, `vscode`, `customer`, `lumen`, `lumen-staging`,
`lumen-api`, `lumen-api-staging`, `alerts`. `www` has no record, so it is an unused name: it did not resolve
before and is expected to reach Caddy after.

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | `apply.yml` root `prod` (PR 3) | 2 added, 1 changed, 0 destroyed | owner |
| 4-5 | The names above, before and after | `diff` is empty (SC-002) | to record |
| 6 | 10 random unused names over HTTPS; one over HTTP | Valid certificate and Caddy's answer 10 of 10 (SC-001); HTTP redirects | to record |
| 7 | MX and TXT records, before and after | Unchanged | to record |
| 8 | Global plan after the apply | No changes: the wildcard is accepted | to record |

## Images and totals

| # | Check | Expected | Actual |
|---|---|---|---|
| 9 | Push a small arm64 image to `fabrica/sites`; fetch it by digest on `app` | Works with the existing logins (SC-005) | owner |
| 10 | Dry run of `registry-cleanup.yml` | Every `fabrica/sites` image kept as "held" (SC-006) | owner |
| 11 | Bill and outside monitors | 0 USD; the number of monitors unchanged (SC-007) | owner |
