# Quickstart: validating the backup heartbeats (spec 013)

Results go in `docs/proofs/0013-backup-heartbeats.md`. Addresses are never printed: compare hashes.

## 1. Before merge (no cloud)

```bash
scripts/run-tests.sh                              # module, prod and bootstrap tests pass
bash scripts/tests/heartbeat-address.test.sh      # no output carries an address
bash scripts/tests/scope-proof-pons.test.sh       # scope proof lists the six new secrets
pre-commit run --all-files
```

Expected: the tests in [contracts/prod-and-bootstrap.md](./contracts/prod-and-bootstrap.md) pass;
changing any period, grace, severity or switch default makes one fail.

## 2. After PR 1 (bootstrap) and PR 2 (prod) applies

1. PR 1 plan: 1 changed. PR 2 plan: 12 to add, 0 change, 0 destroy; search the plan log for
   `heartbeat/`: no address (SC-005).
2. Better Stack: 7 heartbeats in total (SC-006); the six read back paused with the periods, graces
   and names of [data-model.md](./data-model.md). The drill's 2678400 s period was accepted (R1).
3. `scripts/scope-proof.sh pons`: the production pons identity reads all six;
   `scripts/scope-proof.sh pons-uat-dev` and a server identity are refused.
4. For each check, one request to its address from the owner's laptop: HTTP 200, and record whether
   the paused check shows it (SC-001; R9 **verify**).
5. Wait over 30 hours with all six paused: no email (SC-003).
6. Re-plan prod: no changes (SC-008).

## 3. First switch-on (one staging check is enough to prove the path)

1. Switch-on PR plan: 1 to change (SC-004).
2. With its job signalling nightly, block one night's signal (or wait for pons to skip a run):
   email arrives 30 h after the last signal, within the service's check delay (SC-002). Next signal:
   resolves.
3. Optional (R9): request `<address>/fail` once; record when the email came.
