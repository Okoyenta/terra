# Contract: bootstrap outputs and names other parts rely on

Consumers: later stacks (`global`, `prod`, `uat`, `dev`), pons, fabrica, the owner.
Changing anything here needs a linked change in the consumer (constitution, Definition of done).

## Names (stable; consumers look them up by name, never by reading bootstrap state)

| Thing | Name | Looked up by |
|---|---|---|
| Parent compartment | `ai` | all stacks (data source by name) |
| Environment compartments | `ai/prod`, `ai/uat`, `ai/dev` | the matching stack |
| Vaults | `prod-vault`, `uat-vault`, `dev-vault` | the matching stack, pons |
| Master keys | `<env>-secrets-key` | the matching stack (to create secrets) |
| State buckets | `terraform-state`, `terraform-state-bootstrap`, `terraform-state-uat` | backend partial config |
| State keys | `stacks/<stack>/terraform.tfstate`, `bootstrap/terraform.tfstate` | backend partial config |

## Terraform outputs of `bootstrap`

| Output | Type | Sensitive | Consumer |
|---|---|---|---|
| `compartment_ids` | map(string) keyed `ai`, `prod`, `uat`, `dev`, `terraform` | no | owner (reference) |
| `vault_ids` | map(string) keyed by env | no | owner |
| `state_buckets` | map(string) keyed `stacks`, `bootstrap`, `uat` | no | owner, README |
| `pons_secret_ids` | map(string): `media_prod_s3`, `media_staging_s3`, `r2_backup_prod`, `r2_backup_staging` | no (ids only) | pons |
| `everyday_cloudflare_token` | string | yes | owner copies into `everyday-apply` |
| `bootstrap_plan_cloudflare_token` | string | yes | owner copies into `identity-plan` |
| `pages_deploy_token` | string | yes | owner copies into fabrica CI secrets |
| `identity_policies` | map(list(string)) | no | owner review, scope proof |
| `key_inventory` | list(object{identity, kind, consumer, created, rotate_by}) | no | owner, rotation reminders |

No other output carries a secret value. Plan comments never print sensitive outputs.
