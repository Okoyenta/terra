# Proof: secure transport on appliedintelligent.com (spec 002 US3, PR 4)

Change: `always_use_https` off → on, `min_tls_version` 1.0 → 1.2. Nothing else.
Rollback: revert PR 4 and apply.

## Baseline before the change (2026-12-07, from the owner's laptop)

Checked with `curl` (HTTP status; TLS pinned with `--tlsv1.x --tls-max 1.x`). Control:
`https://www.cloudflare.com/` returned 200, so the network was fine.

| Host | Proxied | `http://` | TLS 1.1 | TLS 1.2 | Note |
|---|---|---|---|---|---|
| customer | yes | 301 → https | 200 | 200 | the only working site; the TLS 1.1 control host |
| admin | yes | 521 | 521 | 521 | origin refuses connections, already broken |
| auth | yes | 522 | 522 | 522 | origin times out, already broken |
| dash | yes | 522 | 522 | 522 | origin times out, already broken |
| apex, www, lab | no | no answer | no answer | no answer | 204.168.176.4 does not answer; not proxied, so this change cannot affect them |

The settings only act on proxied hostnames. Expected after the change: `customer` refuses TLS 1.1
and still serves TLS 1.2; `http://` of every proxied host answers 301 to https; the broken hosts
stay broken in the same way (521/522), which is an origin problem outside this change. Email
(MX via Cloudflare Email Routing) does not use these settings.

## After the change

PR #14, apply run 47854313100 (2026-12-07): `0 added, 2 changed, 0 destroyed`, only the two
`cloudflare_zone_setting` addresses. Drift check run 47855125602 afterwards: exit 0, no changes.

| Host | `http://` | TLS 1.1 | TLS 1.2 | TLS 1.3 | Result |
|---|---|---|---|---|---|
| customer | 301 → https | refused (curl 35) | 200 | 200 | as expected |
| admin | 301 → https | refused | 521 | 521 | redirect and TLS floor work; origin still broken (as before) |
| auth | 301 → https | refused | 522 (timed out) | 522 | same; origin still broken (as before) |
| dash | 301 → https | refused | 522 (timed out) | 522 | same; origin still broken (as before) |

MX after the change: unchanged (route1/2/3.mx.cloudflare.net). No breakage attributable to this
change; no rollback needed.

**Owner check still to do**: send and receive one test email to an @appliedintelligent.com address.
