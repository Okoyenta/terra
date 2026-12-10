# Quickstart: validating the monitoring heartbeat (spec 009)

Results go in `docs/proofs/0009-monitoring-heartbeat.md`.

## 1. Before merge (no cloud)

```bash
scripts/run-tests.sh                 # heartbeat module + prod + bootstrap tests pass
pre-commit run --all-files
```
Expected: module guarantees 1–6 ([contracts/heartbeat-module.md](./contracts/heartbeat-module.md))
pass; breaking period, grace or the pause makes a test fail.

## 2. After PR 1 (bootstrap) and PR 2 (prod) applies

1. PR 2 plan showed 2 to add, 0 to change, 0 to destroy; the address appears nowhere in the plan
   text (search `plan.txt` for `heartbeat/`).
2. In Better Stack: the heartbeat exists, paused, period 60 s, grace 240 s, email on, name as in
   [data-model.md](./data-model.md).
3. Read the secret with pons's credential: it decodes to `{"url": ...}` matching the heartbeat.
   With a server identity: refused. (Owner's laptop, value never printed: compare a hash.)
4. **verify R3**: send one request to the address from the owner's laptop
   (`curl -fsS -o /dev/null -w '%{http_code}'`), confirm HTTP 200 and whether the paused heartbeat
   shows it. Record the answer.
5. Wait over 5 minutes: no email (SC-002).
6. Re-plan prod: no changes (SC-006).

## 3. After PR 3 (switch-on), once pons sends signals

1. PR 3 plan: 1 to change, 0 to add/destroy (SC-003).
2. Heartbeat shows `up`.
3. Stop Alertmanager on `workers` (or block its signal) for 7 minutes: email arrives between 5 and
   6 minutes after the last signal (SC-001). Restart: incident resolves.
