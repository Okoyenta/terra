# Research: Monitoring Heartbeat (spec 009)

Sources: the `betteruptime_heartbeat` schema and docs on the provider's `master` branch
(`internal/provider/resource_heartbeat.go`, `docs/resources/betteruptime_heartbeat.md`); Better Stack's
heartbeat API pages (`/docs/uptime/api/heartbeats/`, `/docs/uptime/api/create-a-hearbeat/`). Prod pins
the provider at `~> 0.22` (lock file: 0.22.5). Items marked **verify** are confirmed at the first plan
or apply, each with a fallback.

## R1 — Period and grace: 60 s + 240 s

- **Decision**: `period = 60`, `grace = 240`. Better Stack "opens an incident when your cron job or
  service doesn't request its URL within period plus grace seconds", so the alert comes 300 s
  (5 minutes) after the last signal, as the spec's assumption reads it. The module takes
  `period_seconds` and `alert_after_seconds` and computes `grace = alert_after_seconds - period_seconds`,
  so the number the spec promises is the number in code.
- **Rationale**: the spec states the user's words ("alerts after 5 minutes of silence"); a grace of
  240 s still tolerates four missed signals, well above the "~20% of period" the provider suggests.
- **Alternatives**: `grace = 300` as the build guide says (alert at 6 minutes; rejected, it contradicts
  the spec); `grace = 0` with `period = 300` (rejected: Alertmanager pings every minute and the spec
  says a signal is expected every minute).
- **Bounds**: the API enforces `period >= 30`, `grace >= 0`; the provider has no validator, so the
  module validates `period_seconds >= 30` and `alert_after_seconds > period_seconds`.

## R2 — The address is a non-sensitive computed attribute

- **Finding**: `url` is a read-only computed string with no `Sensitive` flag; it ends in a secret
  token. No field is `ForceNew`, so the address changes only when the heartbeat is recreated.
- **Decision**:
  - The module never outputs `url`. It writes it to the vault inside
    `sensitive(base64encode(jsonencode({ url = ... })))`, as the Access and MySQL secrets do.
  - Plan text: on create the address is `(known after apply)`; on an in-place update (the switch-on)
    unchanged attributes are hidden, so the live address is not printed.
  - When the heartbeat is replaced (rotation, R6), the plan prints the **old** address going to
    `(known after apply)`. That address is retired by the same apply, so the leak is of a dead
    credential. Spec SC-004 is worded accordingly.
  - State and the saved plan file hold the address, as they hold the tunnel tokens; both stay in the
    private state store and the CI runner (constitution VII, unchanged).
- **Alternatives**: a `terraform_data` wrapper with a sensitive input (rejected: the address is still
  in the heartbeat resource itself); creating the heartbeat by hand and storing only its address
  (rejected: constitution I).

## R3 — Paused at creation, switched on in place

- **Finding**: `paused` is Optional+Computed, sent on create, and patched in place on change.
- **Decision**: `paused = !var.enabled`; prod variable `monitoring_heartbeat_enabled`, default
  `false`, mirroring `sites_monitored` (spec 004). Switch-on is one line in the prod tfvars or the
  default, reviewed in a PR. Because `paused` is set explicitly, a hand pause or resume shows as drift
  in the next plan and the weekly drift check (`drift.yml` already plans prod).
- **verify**: whether signals to a paused heartbeat are recorded is not documented. Quickstart step 3
  checks it. Fallback: before switch-on, the owner confirms from pons's side that Alertmanager's
  calls get HTTP 200, and switches on during a watched 10-minute window (runbook).

## R4 — Notifications

- **Decision**: `email = true`, and `sms`, `call`, `push`, `critical_alert` set `false` explicitly, so
  the plan shows no computed surprises and nothing paid is asked for. No `policy_id`, `team_wait`,
  maintenance window or heartbeat group. The email goes to the team's on-call person, the owner, as
  for the site monitors (spec 004 R12).
- **Alternatives**: SMS/phone (rejected: not on the free plan for a solo team, and email is what the
  other monitors use).

## R5 — Name carries severity, runbook entry and tags

- **Decision**: name =
  `CRITICAL monitoring-silent prod alertmanager managed_by=terra env=prod stack=prod role=monitoring`,
  the same pattern as `modules/uptime-monitor` (the service has no tag or severity fields; spec 004
  plan gate 10). Runbook anchor `monitoring-silent`.
- **Severity**: CRITICAL, because silence means every other alert is also silent.

## R6 — Rotation without a code change

- **Decision**: rotate with the existing `apply.yml` `replace` input on
  `module.monitoring_heartbeat.betteruptime_heartbeat.this`, as `tunnel-token-rotate` does. The new
  heartbeat gets a new address; the vault secret gets a new version in the same apply; pons re-reads
  it and reconfigures Alertmanager. The replacement is created paused or on per the switch.
- **Alternatives**: a rotation counter with `replace_triggered_by` (rejected: a code change for an
  emergency action, and the repo already has the `replace` path).

## R7 — Where the code lives

- **Decision**: new `modules/heartbeat` (one heartbeat plus its vault secret), called from new
  `stacks/prod/heartbeat.tf`. Not folded into `modules/uptime-monitor`: that module watches public
  hostnames and writes no secret; the heartbeat is a different job (constitution V). Mixing two
  providers in one module has precedent (`modules/tunnel`, `modules/access`).
- No new provider: `betteruptime ~> 0.22` and `oci ~> 9.15` are already pinned in prod, so no lock
  file change.

## R8 — Credential and pons access

- **Credential**: the existing `BETTERUPTIME_API_TOKEN` in `everyday-plan`/`everyday-apply` (spec 004
  R12) manages heartbeats too; nothing new. **verify** at the first plan.
  **Outcome** (2026-12-10, apply run 48579876376): the existing token created the heartbeat; no new
  token was needed.
- **pons**: add `pons-betterstack-heartbeat` to the default of `bootstrap`'s `pons_secret_names`.
  Servers read only `server-*` (spec 006), so they cannot read it; the bootstrap test asserts both.
- **Writer**: the everyday prod credential already writes secrets in `prod-vault` (it writes
  `pons-access-ci` and `pons-mysql-admin`), so no new right.

## R9 — Order of changes

- **Decision**: PR 1 bootstrap (pons may read the name; harmless before the secret exists). PR 2 prod
  (heartbeat paused, secret, output, runbook, tests). PR 3, later and linked to the pons change that
  makes Alertmanager send signals: set `monitoring_heartbeat_enabled = true`.

## R10 — Cost and plan limits

- Better Stack free plan: 10 heartbeats; 0 in use, this adds 1. One vault secret in a software-protected
  vault: free. **0 USD.**
