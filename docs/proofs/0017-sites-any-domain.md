# Proof: sites on any domain (spec 017)

Checks are in `specs/017-sites-any-domain/quickstart.md`. Applies run from `main` through CI. Times are UTC.

## Plans before any live change

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | Tests without cloud credentials | All pass | 2026-12-30: all suites and script tests pass locally for each pull request (55 for #121); CI's checks pass on #119, #120 and #121 |
| 2a | Bootstrap plan (PR 1, #119) | No changes, so the list equals the old secret (V1) | 2026-12-30: 0/0/0/0, "No changes" |
| 2b | Global plan (PR 2, #120) | No changes | 2026-12-30: 0/0/0/0; prod too |
| 2c | Prod plan (PR 3) | 2 added (the wildcard record, `fabrica/sites`), 1 changed (`app`'s tunnel configuration), 0 destroyed | 2026-12-30 (#121): 2 added, 1 changed, 0 destroyed; global and dev no changes |
| 3 | Trial draft PR with a made-up second domain | bootstrap, global and prod selected, one file changed (SC-004); global fails on the import | #122 (2026-12-30), one file changed; bootstrap, global and prod selected. **Prod**: 1 added (`*.second.example`), 1 changed (`app`'s tunnel configuration), 0 destroyed. **Global**: fails as expected, Cloudflare answers "Invalid zone identifier" for the made-up zone. **Bootstrap**: 0 added, 1 changed (the everyday Cloudflare token gains the zone, in place, not replaced), 0 destroyed. **Found**: `checks` failed, because global's and prod's tests read the real list and expected one domain, so a second domain would also have needed test changes. Fixed by pinning them to `tests/fixtures/domains-one.yaml`; with the made-up entry in the real list, global's 22 and prod's 51 tests then pass |

## Around the prod apply

Names compared (`scripts/address-baseline.sh`): the apex, `staging`, `auth`, `auth-admin`, `grafana`,
`ssh-app`, `ssh-workers`, `ssh-uat`, `ssh-dev`, `code`, `vscode`, `customer`, `lumen`, `lumen-staging`,
`lumen-api`, `lumen-api-staging`, `alerts`. `www` has no record, so it is an unused name: it did not resolve
before and is expected to reach Caddy after.

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | `apply.yml` root `prod` (PR 3) | 2 added, 1 changed, 0 destroyed | Run 52789983028 (2026-12-30, #121 merged as `1e3a2f2`, approved in `everyday-apply` on the owner's instruction): 2 added, 1 changed, 0 destroyed; done by 16:40 |
| 4-5 | The names above, before and after | `diff` is empty (SC-002) | 2026-12-30, 16:18 and 16:40: all 17 lines identical |
| 6 | 10 random unused names over HTTPS; one over HTTP | Valid certificate and Caddy's answer 10 of 10 (SC-001); HTTP redirects | 2026-12-30, 16:41: 10 of 10 answer over HTTPS with a valid certificate, an empty `404`; `www` too; HTTP gives `301` to HTTPS. **Not fully proved:** Caddy's answer for an unknown name (pons `Caddyfile.j2`) and the tunnel's own catch-all look the same from outside. Settled when pons serves a first site on an unused name, or by one request seen on `app` |
| 7 | MX and TXT records, before and after | Unchanged | 2026-12-30: the MX, SPF, DKIM and DMARC records looked up for the domain and `alerts` are unchanged. One side effect: `_dmarc.appliedintelligent.com`, which has no record, went from "no such name" to "exists, no TXT record", because the wildcard covers it. There was no policy there before either |
| 8 | Global plan after the apply | No changes: the wildcard is accepted | 2026-12-30: `drift.yml` run 52794160320 passes for global, prod and dev |

## Images and totals

| # | Check | Expected | Actual |
|---|---|---|---|
| 9 | Push a small arm64 image to `fabrica/sites`; fetch it by digest on `app` | Works with the existing logins (SC-005) | owner |
| 10 | Dry run of `registry-cleanup.yml` | Every `fabrica/sites` image kept as "held" (SC-006) | owner |
| 11 | Bill and outside monitors | 0 USD; the number of monitors unchanged (SC-007) | owner |
