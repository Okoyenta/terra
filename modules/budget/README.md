# budget

One monthly OCI budget over the whole tenancy, with one email alert rule per entry in `alerts`
(spec 002 US1). Each rule's message names its severity and its `docs/runbook.md` entry. Budget
alerts email their recipients directly; there is no subscription to confirm. The budget has
`prevent_destroy`, because constitution II forbids removing it.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.12 |
| oci | >= 9.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 10.1.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_budget_alert_rule.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_alert_rule) | resource |
| [oci_budget_budget.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_budget) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert\_email | Address that receives every budget alert (data-model.md Alert.recipients). Budget alerts need no subscription. | `string` | n/a | yes |
| alerts | Exactly four alerts keyed by a short name (data-model.md Budget.alerts; Alert.type, Alert.threshold\_type, Alert.threshold, Alert.severity, Alert.runbook). | <pre>map(object({<br/>    type           = string<br/>    threshold_type = string<br/>    threshold      = number<br/>    severity       = string<br/>    runbook        = string<br/>  }))</pre> | n/a | yes |
| amount\_usd | Monthly budget amount in USD (data-model.md Budget.amount\_usd). | `number` | n/a | yes |
| name | Budget display name, for example tenancy-monthly. | `string` | n/a | yes |
| tags | Freeform tags; must include `env` and `stack`. `managed_by = terra` is added by the module (data-model.md Budget.tags). | `map(string)` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy; the budget lives in and targets the whole tenancy (data-model.md Budget.target). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| alert\_rule\_ids | Alert rule OCIDs keyed by alert name. |
| budget\_id | OCID of the budget. |
<!-- END_TF_DOCS -->
