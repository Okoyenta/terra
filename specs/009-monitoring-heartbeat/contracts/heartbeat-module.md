# Contract: `modules/heartbeat`

One outside heartbeat on Better Stack and the vault secret that carries its address. Configures no
provider (`betteruptime` from `BETTERUPTIME_API_TOKEN`, `oci` from the root).

## Inputs

| Name | Type | Default | Validation |
|---|---|---|---|
| `name` | string | — | lower-case words, e.g. `prod alertmanager` |
| `period_seconds` | number | 60 | `>= 30` |
| `alert_after_seconds` | number | 300 | `> period_seconds` |
| `enabled` | bool | — | — (false = paused) |
| `severity` | string | `CRITICAL` | `CRITICAL` or `WARNING` |
| `runbook_entry` | string | `monitoring-silent` | runbook anchor regex |
| `secret_name` | string | — | `^pons-[a-z0-9-]+$` |
| `vault` | object({compartment_id, vault_id, key_id}) | — | — |
| `tags` | map(string) | — | must include `env`, `role`, `stack` |

## Outputs

| Name | Value |
|---|---|
| `heartbeat_id` | Better Stack heartbeat id |
| `paused` | whether the heartbeat is paused |
| `secret_id` | OCID of the vault secret |

There is **no** output of the address, sensitive or not.

## Guarantees (tested in `modules/heartbeat/tests/heartbeat.tftest.hcl`, mocks only)

1. `period = period_seconds`, `period + grace = alert_after_seconds` (60 / 300 by default).
2. `paused = !enabled`.
3. `email = true`; `sms`, `call`, `push`, `critical_alert` false.
4. The name starts with the severity and runbook entry and contains `managed_by=terra`, `env=`,
   `stack=`, `role=`.
5. The secret is named `secret_name`, carries the tags and its content decodes to `{"url": <url>}`.
6. Invalid `period_seconds`, `alert_after_seconds`, `secret_name` or `tags` fail validation.
