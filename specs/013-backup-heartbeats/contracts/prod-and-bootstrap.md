# Contract: bootstrap, prod, runbook

## PR 1 — bootstrap ("Let pons read the backup heartbeat addresses (no spend)")

- `bootstrap/variables.tf`: `pons_secret_names` default gains the six names of
  [data-model.md](../data-model.md) (comment: spec 013 FR-010).
- `scripts/scope-proof.sh`: `pons_prod_secrets` gains the same six (the pons test compares them).
- `bootstrap/tests/invariants.tftest.hcl`: pons's policy names all six; server policies still read
  only `server-*`.
- `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md`: six rows,
  `<name> | prod-vault | {"url"} of the backup heartbeat for <job> | prod stack (spec 013) | pons`.
- Plan: 1 policy updated in place, 0 added, 0 destroyed. Owner applies before PR 2.

## PR 2 — prod ("Add paused outside checks for the six backup jobs (no spend)")

- `modules/heartbeat/variables.tf`: `alert_after_seconds` validation also requires `< 31536000`
  (Better Stack: period and grace each under a year). Test: 31536000 fails, 2851200 passes.
- `modules/heartbeat/outputs.tf`: outputs `name`, `period_seconds`, `alert_after_seconds` (none
  carries the address), so the prod tests can read each check's settings back (added at
  implementation: `terraform test` cannot see resources inside a module call).
- `stacks/prod/backup-heartbeats.tf`: `locals.backup_heartbeats` (the six rows of the data model)
  and `module "backup_heartbeat"` with `for_each`, passing `name`, `severity`,
  `runbook_entry = "backup-silent"`, `period_seconds`, `alert_after_seconds`, `secret_name`,
  `enabled = lookup(var.backup_heartbeats_enabled, each.key, false)`, `vault = local.vault`,
  `tags = merge(local.tags, { role = "backup" })`.
- `stacks/prod/variables.tf`: `backup_heartbeats_enabled` (`map(bool)`, default `{}`, keys
  validated against the six), `betterstack_free_heartbeats` (number, default 10, 1–100).
- `stacks/prod/outputs.tf`: `backup_heartbeat_secret_ids` (map key → secret id) with
  `precondition { condition = 1 + length(local.backup_heartbeats) <= var.betterstack_free_heartbeats }`.
- `stacks/prod/tests/prod.tftest.hcl`:
  1. default plan: six checks, all paused; periods/graces/severities as the data model; names start
     `<SEVERITY> backup-silent `; secrets named as the data model;
  2. `backup_heartbeats_enabled = { postgres_prod = true }`: that check unpaused, the other five paused;
  3. output is a map of six ids and contains no mocked address;
  4. `betterstack_free_heartbeats = 6` fails the output precondition.
- `scripts/tests/heartbeat-address.test.sh`: also fails on an output whose value is a whole
  `module.backup_heartbeat` or `module.monitoring_heartbeat`; message cites spec 009 and 013.
- Plan: 12 to add (6 heartbeats, 6 secrets), 0 to change, 0 to destroy; 1 new output.

## PR 3… — switch-ons (later, each linked to a pons change)

- One key set `true` in `backup_heartbeats_enabled`'s default. Plan: 1 to change (`paused` only).
- Title: "Switch on the outside check for the <job> backup (no spend)".
- Only after that check shows a recorded signal in Better Stack, or pons confirms its job got
  HTTP 200 (R9).

## Rotation (no code change)

`apply.yml`, root `prod`, `replace = module.backup_heartbeat["<key>"].betteruptime_heartbeat.this`,
counts from its plan (1 replaced, 1 secret updated in place). That plan prints the old address,
retired by the apply. pons re-reads the secret.

## Runbook entry `backup-silent` (docs/runbook.md)

- **Alert**: Better Stack heartbeat `<SEVERITY> backup-silent <job> ...`, emailed to the owner.
  All six start paused.
- **Means**: the named job sent no success signal for its period + grace (table of the six with
  cadence, alert-after, pons job, R2 store).
- **Do**: 1. Is `workers` up (`server-down`)? 2. Did the job run and fail (its logs, pons)? A failed
  run sends no signal by design. 3. Did a backup arrive in R2 anyway (then the signal step failed)?
  4. Can `workers` reach Better Stack? 5. Is the job using the current address (compare hashes with
  its secret)? Run the job by hand once fixed; the alert resolves on its signal.
- **Switch on**, **maintenance** (pause by hand = drift, undone by next apply), **rotate**: as above.
