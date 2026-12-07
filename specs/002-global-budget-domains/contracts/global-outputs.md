# Contract: `stacks/global` outputs

Read by later stacks (prod, uat, dev) through `terraform_remote_state` on
`stacks/global/terraform.tfstate` in bucket `terraform-state`. This is the one allowed direction of
cross-stack reads (constitution IV). Changing or removing an output here needs the consuming
stack's change linked in the same PR.

| Output | Type | Sensitive | Consumer | Purpose |
|---|---|---|---|---|
| `zone_ids` | map(string): domain name → zone id | no | prod (brief 4: tunnel DNS), dev | create records in an adopted zone without hard-coding ids |
| `domain_names` | list(string) | no | prod, dev | validation of hostnames against managed domains |
| `budget_id` | string | no | none yet | reference for later monitoring |

No secrets are output. Nothing here is consumed by pons.
