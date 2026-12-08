# uptime-monitor

Outside uptime checks of public hostnames on Better Stack's free plan (spec 004): one monitor per
hostname, `https://<hostname>/` every 3 minutes, emailing the team. Monitors start paused (`enabled
= false`) until the sites are served. The name carries the severity, the runbook entry and the tag
marker, since Better Stack monitors have no tags.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| betteruptime | >= 0.20 |

## Providers

| Name | Version |
| ---- | ------- |
| betteruptime | >= 0.20 |

## Resources

| Name | Type |
| ---- | ---- |
| [betteruptime_monitor.this](https://registry.terraform.io/providers/BetterStackHQ/better-uptime/latest/docs/resources/monitor) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| enabled | Whether the monitors run. False (paused) until the sites are served; the pons brief that serves them sets it (spec 004 FR-022). | `bool` | n/a | yes |
| hostnames | Public hostname => role of the server that serves it (data-model.md Site monitor). Each gets one monitor of https://<hostname>/. | `map(string)` | n/a | yes |
| tags | Must include `env` and `stack`; carried in each monitor's name as the tag marker (plan.md gate 10). | `map(string)` | n/a | yes |
| runbook\_entry | docs/runbook.md entry named in each monitor. | `string` | `"site-down"` | no |
| severity | Severity named in each monitor (constitution X). | `string` | `"CRITICAL"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| monitor\_ids | Hostname => Better Stack monitor id. |
| paused | Hostname => whether its monitor is paused. |
<!-- END_TF_DOCS -->
