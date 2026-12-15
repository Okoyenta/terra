# Proof 0012: alert mail

Spec 012 (`specs/012-alert-mail`); steps in its `quickstart.md`. Times are UTC. Passwords and the owner's
address are left out. Empty cells are still to be done.

## Applies

| # | Root | Expected (add / change / destroy) | Run | Result |
|---|---|---|---|---|
| 1 | `bootstrap` (rights, log filter) | 0 / 4 / 0 | [49382691197](https://github.com/Okoyenta/terra/actions/runs/49382691197), 2026-12-14 20:16 | 0 added, 4 changed, 0 destroyed |
| 2 | `global` (sender, records) | 6 / 0 / 0 | [49389393304](https://github.com/Okoyenta/terra/actions/runs/49389393304), 2026-12-14 | 6 added, 0 changed, 0 destroyed |
| 3 | `prod` (alarms) | 6 / 0 / 0 | [49390020603](https://github.com/Okoyenta/terra/actions/runs/49390020603), 2026-12-14 | 6 added, 0 changed, 0 destroyed; all six alarms OK at 20:54 |
| 4 | `bootstrap` (credential) | 7 / 1 / 0 | [49403462957](https://github.com/Okoyenta/terra/actions/runs/49403462957), 2026-12-14 | 7 added, 1 changed, 0 destroyed; the log shows the password only as `(known after apply)` |

Apply 1 prints no credential, so the log filter is proved by its test there, and on a real removal by
proof 11. The plan step's log still shows the plan and its counts: yes.

## Existing mail, before and after apply 2

Looked up at 1.1.1.1 on 2026-12-14, 20:20 and 20:51.

| What | Before | After |
|---|---|---|
| MX `appliedintelligent.com` | 6 route1, 61 route2, 69 route3 `.mx.cloudflare.net` | identical |
| TXT `appliedintelligent.com` (SPF and site verification) | `v=spf1 include:_spf.mx.cloudflare.net ~all`; `google-site-verification=I6FI…` | identical |
| TXT `cf2024-1._domainkey.appliedintelligent.com` | RSA key, `p=MIIBIjAN…IDAQAB` | identical |
| A message from an outside account to a domain address | not tested: the owner chose to skip it (2026-12-14) | not tested |

## Proofs

| # | What | Expected | Result |
|---|---|---|---|
| 1 | `scripts/alert-mail-proof.sh` | 3 accepted; both other senders and the wrong password refused | 2026-12-14 22:22, from `app`, run with the owner's `DEFAULT` profile (no pons profile on the laptop): 6/6 pass; 3 accepted, other address on the subdomain `refused (535)`, address on the main domain `refused (535)`, wrong password `refused (535)` |
| 2 | Headers of the three messages | inbox, within 5 minutes; SPF, DKIM and DMARC pass | |
| 3 | Existing mail (table above) | unchanged | records identical; delivery of a message not tested |
| 4 | `scripts/scope-proof.sh pons` and `pons-uat-dev` | allowed; refused | |
| 5 | The secret, read by a production, a uat or dev server | refused each time | by policy, as in spec 006: on 2026-12-15, `prod-servers-policy`, `uat-servers-policy` and `dev-servers-policy` allow only `server-*` secrets; `pons-uat-dev-policy` only `pons-access-ci` in uat and dev. A read from a server needs the OCI SDK installed on it, which is pons's work |
| 6 | The identity's sign-in methods | one SMTP credential; nothing else | 2026-12-14: one SMTP credential; no API key, auth token, S3 key, DB or OAuth2 credential. Capabilities: SMTP on; API key, auth token, console password and S3 key off. DB and OAuth2 client credentials show as on, as for every user (the provider cannot set them) |
| 7 | `EmailsAccepted` against the mail sent | equal | 3 sent; `EmailsAccepted` 3 (both `[1h]` and the alarm's `[1d]`); `EmailsRelayed` 3; no bounce, suppression, block or complaint. Alarms OK |
| 8 | Cross the volume limit | one warning from `prod-alerts` | |
| 9 | Mail to an address that does not exist | the undelivered alarm fires | |
| 10 | A routine rotation from the runbook | no gap; the old credential refused; time taken | |
| 11 | Search of every run's log, after 10 | no password | |
| 12 | Public DMARC record | `v=DMARC1; p=reject` | as expected, 2026-12-14 20:51 |

## Verified on the first real run

| # | What | Result |
|---|---|---|
| V1 | The DKIM key is created before its CNAME exists | yes, in 28 s (apply 2); Oracle showed it active at 21:20, after needing attention at 20:54 |
| V2 | The sender is created before DKIM is active | yes (apply 2) |
| V3 | OCI accepts the condition on the sender's address | yes: policy created, and proof 1 shows it allows the approved sender and refuses others |
| V4 | `read credentials` is enough to refresh a plan | |
| V5 | The `1d` alarm interval | accepted when the alarm was created; that it counts correctly is proof 7 |
| V6 | The six metrics appear in `ai/prod` | `EmailsAccepted` and `EmailsRelayed` appear and match; the four failure metrics only appear once such mail happens (proof 9) |
| V7 | Cost on the first invoice with mail on it | |

Also open: the first weekly drift check after the last apply is clean.
