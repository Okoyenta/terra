# Data Model: Monitoring Heartbeat (spec 009)

## Heartbeat (`betteruptime_heartbeat`, Better Stack)

| Field | Value | Rule |
|---|---|---|
| name | `CRITICAL monitoring-silent prod alertmanager managed_by=terra env=prod stack=prod role=monitoring` | carries severity, runbook entry, tag marker (FR-006) |
| period | 60 s | `period_seconds >= 30` (API) |
| grace | 240 s | `alert_after_seconds - period_seconds`; alert at 300 s of silence (FR-002) |
| email | true | owner notified (FR-003) |
| sms, call, push, critical_alert | false | nothing paid |
| paused | `!monitoring_heartbeat_enabled` | default paused (FR-004) |
| url (computed) | secret address | never output; copied to the vault (FR-008, FR-009) |

**States**: `paused` (created) → `up` (signals arriving, switched on) → `down` (300 s silence; owner
emailed) → `up` (signals resume; resolves on its own). A hand pause is drift.
Replacement (rotation or hand deletion) → new `url` → new secret version.

## Heartbeat secret (`oci_vault_secret`, `prod-vault`)

| Field | Value |
|---|---|
| secret_name | `pons-betterstack-heartbeat` |
| content | BASE64 of `{"url": "<heartbeat address>"}`, wrapped in `sensitive()` |
| writer | prod stack (everyday credential) |
| reader | pons (named in `pons_secret_names`); not servers |
| tags | `env=prod`, `role=monitoring`, `stack=prod`, `managed_by=terra` |
| id | prod output `monitoring_heartbeat_secret_id` |

## Switch-on setting

`monitoring_heartbeat_enabled` (prod, bool, default `false`). True only after signals arrive (PR 3).
