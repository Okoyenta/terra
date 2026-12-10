# Contract: prod, bootstrap, handover, runbook

## PR 1 — bootstrap

- `bootstrap/variables.tf`: `pons_secret_names` default gains `pons-betterstack-heartbeat`
  (comment: spec 009 FR-010).
- `bootstrap/tests/invariants.tftest.hcl`: pons's policy names the secret; server policies still
  read only `server-*`.
- `specs/001-bootstrap-change-pipeline/contracts/vault-secrets.md`: row
  `pons-betterstack-heartbeat | prod-vault | {"url"} | prod stack (spec 009) | pons`.
- Plan: 1 policy updated in place. Owner applies.

## PR 2 — prod (title: "Add the paused outside heartbeat for prod monitoring (no spend)")

- `stacks/prod/heartbeat.tf`: `module "monitoring_heartbeat"` with `name = "prod alertmanager"`,
  `enabled = var.monitoring_heartbeat_enabled`, `secret_name = "pons-betterstack-heartbeat"`, the
  prod vault, `tags = merge(local.tags, { role = "monitoring" })`.
- `stacks/prod/variables.tf`: `monitoring_heartbeat_enabled` (bool, default `false`).
- `stacks/prod/outputs.tf`: `monitoring_heartbeat_secret_id` — handover to pons.
- `stacks/prod/tests/prod.tftest.hcl`: default plan has the heartbeat paused, 60/300, secret named
  `pons-betterstack-heartbeat`; `monitoring_heartbeat_enabled = true` unpauses it; no output value
  contains the mocked address.
- Plan: 2 to add (heartbeat, secret), 0 to change, 0 to destroy; 1 new output.

## PR 3 — switch-on (later, linked to pons)

- `monitoring_heartbeat_enabled = true`. Plan: 1 to change (the heartbeat, `paused` only).
  Title: "Switch on the outside heartbeat for prod monitoring (no spend)".

## Handover to pons

| What | How |
|---|---|
| Heartbeat address | vault secret `pons-betterstack-heartbeat`, JSON `{"url"}`; id in output `monitoring_heartbeat_secret_id` |
| What pons does with it | Alertmanager sends a request to `url` every minute (an always-firing "watchdog" alert routed to a webhook receiver, `repeat_interval: 1m`); linked pons change |
| After rotation | pons re-reads the secret and reloads Alertmanager |

## Runbook entry `monitoring-silent` (docs/runbook.md)

- **Means**: no signal from Alertmanager for 5 minutes; every other prod alert may be silent too.
- **Check**: `workers` up (OCI console, `server-down` alarm); Alertmanager container running;
  `workers` can reach `uptime.betterstack.com` (NAT); the address in Alertmanager matches the vault.
- **Switch on**: only after the heartbeat shows recent signals (or pons confirms HTTP 200); merge PR 3;
  watch 10 minutes.
- **Maintenance over 5 minutes**: accept the alert, or pause on the service for the window; the next
  plan shows it as drift and the next apply undoes it.
- **Rotate** (address leaked or heartbeat deleted): `apply.yml`, root `prod`,
  `replace = module.monitoring_heartbeat.betteruptime_heartbeat.this`, approve in `infra-prod`; pons
  re-reads the secret.
