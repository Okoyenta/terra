# site-domains

Checks the domains list (`stacks/domains.yaml`) and derives what each stack needs from it. It has no
resources and no providers; bootstrap, global and prod all call it, so they agree on every domain (spec
017 research R1).

| Output | Used by |
|---|---|
| `domains` | global: adopts each zone with its records and settings |
| `zone_ids` | bootstrap: the zones the everyday Cloudflare token manages |
| `wildcards` | prod: `*.<domain>`, and `<domain>` if `apex`, on `app`'s tunnel |
| `accepted_names` | global: the names it accepts as prod's |

`domains` is typed `any` and its attribute names are validated, because an object type with optional
attributes would silently drop a misspelt one.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| domains | The decoded stacks/domains.yaml: domain => { zone\_id, apex, retired, records, registration } (data-model.md Domain entry.zone\_id, .apex, .retired, .records, .registration). Only zone\_id is required. | `any` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| accepted\_names | Domain => names prod's tunnel holds there: the wildcard, and the domain itself when routed. Retired domains included, so global accepts the records until prod has removed them. |
| domains | Every listed domain => { zone\_id, apex, retired, records, registration }, defaults filled in (global adopts these). |
| wildcards | Domain => { zone\_id, apex } for each domain that is not retired: what prod routes to the web proxy on app. |
| zone\_ids | Every listed zone id, retired domains included, sorted: the zones the everyday Cloudflare token manages (bootstrap). |
<!-- END_TF_DOCS -->
