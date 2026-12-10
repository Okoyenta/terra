# Proof: prod monitoring heartbeat (spec 009)

To be recorded by the owner after each apply (tasks T009, T036, T037, T040). Applies run from `main`
through CI. Times are UTC. The heartbeat address never appears here: compare it by hash only.

## Part 1: bootstrap and prod, heartbeat paused (PR 1, PR 2; quickstart.md §2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | bootstrap apply (PR 1): pons policy names `pons-betterstack-heartbeat` | 0 added, 1 changed, 0 destroyed | Run 48576898193 (2026-12-10 15:11 UTC, #54 merged as `1c010e6`): 0 added, 1 changed (`pons-policy` in place), 0 destroyed |
| 1 | `apply.yml` root `prod` (PR 2); plan text searched for `heartbeat/` | 2 added, 0 changed, 0 destroyed; address not in the plan | Run 48579876376 (2026-12-10 15:25 UTC, #55 merged as `0b4c57f`): 2 added, 0 changed, 0 destroyed; heartbeat id 559533; the address appears 0 times in the plan and apply log |
| 2 | Better Stack: the heartbeat's settings | paused; period 60 s; grace 240 s; email on, SMS/call/push off; name `CRITICAL monitoring-silent prod alertmanager managed_by=terra env=prod stack=prod role=monitoring` | |
| 3 | `scope-proof.yml` (`uat`, `dev-operator` rows) and `PONS_PROFILE=<pons> scripts/scope-proof.sh pons`: reads of `pons-betterstack-heartbeat`; servers by spec 006's `server-*` narrowing | pons: allowed (value discarded); uat, dev-operator: denied; optionally, the owner compares the secret's `url` hash with the heartbeat's address || `scope-proof.yml` run 48582749041 (2026-12-10, `main` at `e63df21`): `uat` denied, `dev-operator` denied; all six identity jobs passed. pons read: pending the owner's laptop run |
| 4 | One request to the address from the owner's laptop (research R3 **verify**) | HTTP 200; record whether the paused heartbeat shows it | |
| 5 | Wait over 5 minutes with the heartbeat paused | no email (SC-002) | |
| 6 | Next prod plan (or `drift.yml`) | no changes (SC-006) | `drift.yml` run 48580705465 (2026-12-10 15:28 UTC): prod plan exit code 0, no changes. (Global failed in the same run for spec 008 reasons: unapplied R2 stores and R2 not enabled in the Cloudflare account; issue #56.) |

## Part 2: switch-on (PR 3; quickstart.md §3)

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | PR 3 plan and `apply.yml` root `prod` | 0 added, 1 changed (the heartbeat's `paused` only), 0 destroyed (SC-003) | |
| 2 | Better Stack heartbeat status | `up` | |
| 3 | Stop Alertmanager on `workers` for 7 minutes, then start it | email 5–6 minutes after the last signal (SC-001); the incident resolves after the restart | |
