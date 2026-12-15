# Proof: backup heartbeats (spec 013)

To be recorded by the owner after each apply (tasks T011, T036, T037, T040). Applies run from `main`
through CI. Times are UTC. No address appears here: compare by hash only.

## Part 1: bootstrap and prod, all six paused (PR 1, PR 2; quickstart.md §2)

| # | Check | Expected | Actual |
|---|---|---|---|
| 0 | bootstrap apply (PR 1): pons policy names the six secrets | 0 added, 1 changed, 0 destroyed | |
| 1 | `apply.yml` root `prod` (PR 2); plan text searched for `heartbeat/` | 12 added, 0 changed, 0 destroyed; no address in the plan (SC-005) | |
| 2 | Better Stack: heartbeat count, and the six checks' settings | 7 heartbeats in total (SC-006); each paused, period, grace and name as data-model.md; email on, SMS/call/push off; the drill's period 2678400 s accepted (research R1 **verify**) | |
| 3 | `PONS_PROFILE=<pons> scripts/scope-proof.sh pons` and `scripts/scope-proof.sh pons-uat-dev` | pons reads all six (values discarded); `pons-uat-dev` denied; servers by spec 006's `server-*` narrowing | |
| 4 | One request to each check's address from the owner's laptop (research R9 **verify**) | HTTP 200 for all six (SC-001); record whether the paused checks show the signal | |
| 5 | Wait over 30 hours with all six paused | no email (SC-003) | |
| 6 | Next prod plan (or `drift.yml`) | no changes (SC-008) | |

## Part 2: first switch-on (a staging check; quickstart.md §3)

| # | Check | Expected | Actual |
|---|---|---|---|
| 1 | Switch-on PR plan and `apply.yml` root `prod` | 0 added, 1 changed (that check's `paused` only), 0 destroyed (SC-004) | |
| 2 | Block one night's signal (or wait for a skipped run) | email 30 h after the last signal, within the service's check delay (SC-002); resolves at the next signal | |
| 3 | Optional: one request to `<address>/fail` (research R9) | record when the email arrived | |
