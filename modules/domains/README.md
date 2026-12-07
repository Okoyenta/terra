# domains

Account-wide checks for the managed domains (spec 002 US2). Writes nothing.

- A precondition on output `domain_names` fails when the account holds a zone that is not in code.
- Registration settings (`auto_renew`, `locked`, `privacy_mode`) are **verified, not managed**
  (exception E1): Cloudflare provider v5 has no registrar resource. A change to them is a dashboard
  step followed by the matching code change, and a mismatch fails the plan
  (docs/runbook.md#registrar-change).
- Domains registered outside Cloudflare Registrar are listed in `registration_exceptions`
  (exception E3).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | >= 5.30 |
| http | >= 3.5 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |
| http | 3.6.3 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_zones.live](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/data-sources/zones) | data source |
| [http_http.registration](https://registry.terraform.io/providers/hashicorp/http/latest/docs/data-sources/http) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| account\_id | Cloudflare account whose zones and registrations are checked. | `string` | n/a | yes |
| cloudflare\_read\_token | Read-only Cloudflare token (the global-plan token) used to read registration settings. Never printed. | `string` | n/a | yes |
| domains | Every domain managed in code, keyed by name (data-model.md Domain.name, Domain.registration; Registration.auto\_renew, Registration.locked, Registration.privacy\_mode). A null registration is only allowed for a domain in registration\_exceptions. | <pre>map(object({<br/>    registration = optional(object({<br/>      auto_renew   = bool<br/>      locked       = bool<br/>      privacy_mode = string<br/>    }))<br/>  }))</pre> | n/a | yes |
| live\_zone\_names | Leave null to read the account's live zones (normal use). Tests set it, because Terraform cannot mock the data source's nested list. | `list(string)` | `null` | no |
| registration\_exceptions | Domains whose registration is not checked, each a recorded exception in plan.md Complexity Tracking (for example E3: registered outside Cloudflare Registrar). | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| domain\_names | Sorted list of managed domain names. |
| verified\_registrations | Domains whose registration settings were read and matched code (empty when all are exceptions). |
<!-- END_TF_DOCS -->
