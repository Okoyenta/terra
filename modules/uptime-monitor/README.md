# uptime-monitor

Outside uptime checks of public hostnames on Better Stack's free plan (spec 004): one monitor per
hostname, every 3 minutes, emailing the team. By default a monitor expects a success status from
`https://<hostname>/`; a hostname with a `keyword` is checked for that text on its own `path`, so it
fails when the service behind it is broken, not only when nothing answers (spec 014). Each monitor
is paused until its own key in `enabled` is true; an unknown key fails the plan. The name carries
the severity, the runbook entry and the tag marker, since Better Stack monitors have no tags.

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
| hostnames | Public hostname => role of the server that serves it, and optionally the page to check (path), the text it must contain (keyword) and the runbook entry its alert names (data-model.md Site monitor; spec 014 research R4). Without a keyword the monitor expects a success status from https://<hostname><path>. | <pre>map(object({<br/>    role          = string<br/>    path          = optional(string, "/")<br/>    keyword       = optional(string)<br/>    runbook_entry = optional(string, "site-down")<br/>  }))</pre> | n/a | yes |
| tags | Must include `env` and `stack`; carried in each monitor's name as the tag marker (plan.md gate 10). | `map(string)` | n/a | yes |
| enabled | Hostname => true to switch its monitor on. A missing key is off (paused). Each address is switched on by itself once it is served (spec 014 FR-008); a key that is not in hostnames fails the plan. | `map(bool)` | `{}` | no |
| severity | Severity named in each monitor (constitution X). | `string` | `"CRITICAL"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| checks | Hostname => what its monitor checks: url, monitor\_type, required\_keyword and name (spec 014; lets stacks test their settings). |
| monitor\_ids | Hostname => Better Stack monitor id. |
| paused | Hostname => whether its monitor is paused. |
<!-- END_TF_DOCS -->
