# heartbeat

An outside heartbeat on Better Stack's free plan, and the vault secret that carries its address to
pons. Prod uses it for the monitoring system (spec 009, Alertmanager every 60 s) and for the six
backup jobs (spec 013, nightly to monthly, `stacks/prod/backup-heartbeats.tf`). The sender signals
every `period_seconds`; after `alert_after_seconds` of silence (under a year) Better Stack emails the
team. The heartbeat starts paused (`enabled
= false`) until signals arrive. The name carries the severity, the runbook entry and the tag marker,
since Better Stack heartbeats have no tags.

The address is a credential (whoever holds it can keep the heartbeat quiet). It is written only to
the vault secret `secret_name` as JSON `{"url"}` and is **never an output**;
`scripts/tests/heartbeat-address.test.sh` enforces that. Switching `enabled` changes only `paused`,
in place, so the address stays the same. Rotate with `apply.yml` `replace` on
`betteruptime_heartbeat.this` (runbook `monitoring-silent`).


<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| betteruptime | >= 0.22 |
| oci | >= 9.15 |

## Providers

| Name | Version |
| ---- | ------- |
| betteruptime | >= 0.22 |
| oci | 10.0.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [betteruptime_heartbeat.this](https://registry.terraform.io/providers/BetterStackHQ/better-uptime/latest/docs/resources/heartbeat) | resource |
| [oci_vault_secret.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/vault_secret) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| enabled | Whether the heartbeat alerts. False (paused) until the monitoring system sends signals (spec 009 FR-004). Changing it changes only `paused`, in place (FR-005). | `bool` | n/a | yes |
| name | What sends the signals, in lower-case words (for example `prod alertmanager`). Part of the heartbeat's name (spec 009 data-model.md Heartbeat.name). | `string` | n/a | yes |
| secret\_name | Name of the vault secret that carries the heartbeat's address to pons (spec 009 FR-008). | `string` | n/a | yes |
| tags | Must include `env`, `role` and `stack`; `managed_by = terra` is added. Carried on the secret and, as the tag marker, in the heartbeat's name. | `map(string)` | n/a | yes |
| vault | Where the address is stored for pons: the environment's compartment, vault and key. | <pre>object({<br/>    compartment_id = string<br/>    vault_id       = string<br/>    key_id         = string<br/>  })</pre> | n/a | yes |
| alert\_after\_seconds | Seconds of silence since the last signal before the owner is alerted: the period plus the grace (spec 009 FR-002, research R1). | `number` | `300` | no |
| period\_seconds | How often a signal is expected, in seconds (spec 009 FR-002). | `number` | `60` | no |
| runbook\_entry | docs/runbook.md entry named in the heartbeat. | `string` | `"monitoring-silent"` | no |
| severity | Severity named in the heartbeat (constitution X). | `string` | `"CRITICAL"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| alert\_after\_seconds | Seconds of silence after the last signal before the owner is alerted (period plus grace). |
| heartbeat\_id | Better Stack heartbeat id. |
| name | The heartbeat's name: severity, runbook entry, what it watches and the tag marker. |
| paused | Whether the heartbeat is paused. |
| period\_seconds | How often a signal is expected, in seconds. |
| secret\_id | OCID of the vault secret holding the heartbeat's address; pons reads the value with its own credential. |
<!-- END_TF_DOCS -->
