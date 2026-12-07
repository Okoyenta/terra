# global

Account-wide resources (spec 002): the tenancy budget now; the adopted Cloudflare zones, records,
zone settings and the registration check come next (PR 3 of spec 002). This stack only calls
modules. Other stacks read its outputs through `terraform_remote_state`; it reads no other stack.

- **Applies** run only through `apply.yml` on `main` with the four-number counts of the plan
  reviewed on the pull request (root `global`).
- **Drift**: `drift.yml` plans this stack every Monday with read-only credentials; a non-empty or
  failed plan comments on the single `drift` issue and fails (docs/runbook.md#drift).
- **Budget**: 20 USD a month; alerts at 1 USD actual, 50 % and 100 % actual, and 100 % forecast,
  emailed to `TF_VAR_ALERT_EMAIL` (docs/runbook.md#budget-any-spend and the three entries after it).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | ~> 5.30 |
| http | ~> 3.5 |
| oci | ~> 9.15 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| budget | ../../modules/budget | n/a |
| dns | ../../modules/dns | n/a |
| domains | ../../modules/domains | n/a |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert\_email | Address that receives the budget alerts (spec 002 FR-002, FR-003). | `string` | n/a | yes |
| cloudflare\_account\_id | Cloudflare account that owns the zones. | `string` | n/a | yes |
| cloudflare\_read\_token | Read-only global-plan token, used only to read registration settings (spec 002 research.md R6). | `string` | n/a | yes |
| region | Home region identifier, for example eu-frankfurt-1. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment); the budget covers all of it. | `string` | n/a | yes |
| oci\_profile | Profile in ~/.oci/config used to authenticate; CI writes the CI profile. | `string` | `"DEFAULT"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| budget\_id | OCID of the tenancy budget. |
| domain\_names | Sorted list of managed domain names. |
| zone\_ids | Map of managed domain name to Cloudflare zone id. |
<!-- END_TF_DOCS -->
