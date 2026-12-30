# global

Account-wide resources (spec 002). This stack only calls modules. Other stacks read its outputs
through `terraform_remote_state`; it reads no other stack.

## What it owns

- **Budget** (`modules/budget`): 20 USD a month over the whole tenancy. Alerts go to
  `TF_VAR_ALERT_EMAIL` at 1 USD actual, 50 % and 100 % actual, and 100 % forecast
  (docs/runbook.md#budget-any-spend and the three entries after it).
- **Cloudflare zones** (`modules/dns`, one call per domain): the zone (`prevent_destroy`), every
  record, and two settings only, `always_use_https` and `min_tls_version`. Any live record not in
  code fails the plan (docs/runbook.md#unmanaged-dns).
- **Domain checks** (`modules/domains`): any zone in the account that is not in code fails the
  plan. Registration settings (auto-renew, lock, privacy) are verified, not written (exception E1):
  a change to them is made in the Cloudflare dashboard, then in code. Domains registered elsewhere
  are in `registration_exceptions` (E3: appliedintelligent.com, at Spaceship).
- **Backup stores** (`modules/r2`, `backups.tf`, spec 008): `ai-backups-prod` (deleted at 30 days,
  locked for those 30 days) and `ai-backups-staging` (deleted at 7 days, no lock); both abandon
  unfinished uploads after 7 days, and neither is public. The keys are bootstrap's, in the prod vault
  as `pons-r2-backup-prod` / `pons-r2-backup-staging`. Prod backups cannot be deleted or overwritten
  before day 30 (docs/runbook.md#backup-restore).
- **Product web apps** (`modules/products`, `modules/pages`, `products.tf`, spec 016): for each entry
  in `../products.yaml` (shared with prod), Direct Upload Pages projects `<p>` and `<p>-staging`, their
  custom domains and proxied CNAMEs to their `*.pages.dev` names. The product's API names
  (`<p>-api`, `<p>-api-staging`) are accepted as prod's tunnel names. Adding a product is one entry
  (docs/runbook.md#product-add). Pages projects cannot carry tags (constitution X; the gap spec 008
  recorded): the records carry `managed_by=terra env=prod stack=global role=web-app` as their comment.
- **R2 usage check**: `drift.yml` compares total R2 storage with `r2_usage_alert_gb` (8) every
  Monday (docs/runbook.md#r2-usage); Cloudflare has no usage alert for R2 on this plan.

## How it changes

- **Applies** run only through `apply.yml` on `main` with the four-number counts of the plan
  reviewed on the pull request (root `global`).
- **Drift**: `drift.yml` plans this stack every Monday with read-only credentials. A non-empty or
  failed plan comments on the single `drift` issue and fails (docs/runbook.md#drift).
- **Guard**: a plan that destroys or replaces a backup store (bucket, lifecycle or lock), a Pages
  project or a Pages custom domain (spec 016 research R6) fails on the pull request unless it carries
  the `allow-destroy` label
  (docs/runbook.md#allow-destroy). Records and settings are not guarded.


## Adopting a new domain

A domain is one entry in [`stacks/domains.yaml`](../domains.yaml), read by bootstrap, this stack and prod
(spec 017). Its header lists the attributes.

1. Prepare the pull request first: from the moment the owner adds the zone at Cloudflare, every global plan
   fails until its entry is merged.
2. Add the domain at Cloudflare and take its zone id. If it already holds records, list them with
   `scripts/cloudflare-inventory.sh` (read-only token) and put them in the entry, exactly as live.
3. Apply bootstrap first, so the everyday token can write the zone, then global, then prod.
4. `imports.tf` picks the zone, records and settings up by itself. The global plan must read
   `<1 + records + 2> to import, 0 to add, 0 to destroy`; it may change the two settings to always HTTPS and
   TLS 1.2, the same for every domain.
5. Deleting an entry fails the plan, because zones cannot be destroyed from code: set `retired: true`.

## Recording an exception

- **A live record that cannot stay in code**: add its key `"<type> <name> <content>"` to
  `unmanaged_record_exceptions` in that domain's `domain_*.tf` locals (listed in `local.domain_details`), with a row in plan.md Complexity
  Tracking.
- **A registration that cannot be read**: leave `registration` out of the domain's entry; it is then in
  `registration_exceptions`, unchecked.

## Outputs for other stacks

`zone_ids` (domain → zone id), `domain_names`, `budget_id`
(specs/002-global-budget-domains/contracts/global-outputs.md).

For pons (specs/008-r2-backups-pages/contracts/global-and-bootstrap.md): `r2_buckets`, `r2_endpoint`.
The drift run uses `r2_usage_alert_bytes`. None carries a key or token.

For fabrica (specs/016-product-addresses/contracts/handover.md): `web_apps`, each product's projects,
addresses and `*.pages.dev` names.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | ~> 5.30 |
| http | ~> 3.5 |
| oci | ~> 9.15 |
| random | ~> 3.9 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | 9.15.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| alert\_mail | ../../modules/alert-mail | n/a |
| backups | ../../modules/r2 | n/a |
| budget | ../../modules/budget | n/a |
| dns | ../../modules/dns | n/a |
| domains | ../../modules/domains | n/a |
| products | ../../modules/products | n/a |
| site\_domains | ../../modules/site-domains | n/a |
| uat\_access | ../../modules/access | n/a |
| uat\_alerts | ../../modules/alert-topic | n/a |
| uat\_tunnel | ../../modules/tunnel | n/a |
| web\_apps | ../../modules/pages | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_identity_compartments.ai](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_identity_compartments.prod](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_identity_compartments.uat](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_compartments) | data source |
| [oci_kms_keys.uat_secrets](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/kms_keys) | data source |
| [oci_kms_vaults.uat](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/kms_vaults) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| alert\_email | Address that receives the budget alerts (spec 002 FR-002, FR-003). | `string` | n/a | yes |
| cloudflare\_account\_id | Cloudflare account that owns the zones. | `string` | n/a | yes |
| cloudflare\_read\_token | Read-only global-plan token, used only to read registration settings (spec 002 research.md R6). | `string` | n/a | yes |
| region | Home region identifier, for example eu-frankfurt-1. | `string` | n/a | yes |
| tenancy\_ocid | OCID of the tenancy (the root compartment); the budget covers all of it. | `string` | n/a | yes |
| domains\_file | Path, relative to this stack, of the domains list shared with bootstrap and prod (spec 017 research R1). Leave the default; tests set fixtures. | `string` | `"../domains.yaml"` | no |
| oci\_profile | Profile in ~/.oci/config used to authenticate; CI writes the CI profile. | `string` | `"DEFAULT"` | no |
| products\_file | Path, relative to this stack, of the products list shared with prod (spec 016 research R1). Leave the default; tests set fixtures. | `string` | `"../products.yaml"` | no |
| r2\_usage\_alert\_gb | Total R2 storage, in GB, above which the weekly drift run fails and opens an issue (spec 008 FR-016, research R4). The free tier is 10 GB. | `number` | `8` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| budget\_id | OCID of the tenancy budget. |
| domain\_names | Sorted list of managed domain names. |
| r2\_buckets | Backup store names keyed prod and staging, for pons's backup jobs. |
| r2\_endpoint | The account's S3-compatible R2 endpoint (also in each pons-r2-backup-* vault secret). |
| r2\_usage\_alert\_bytes | Total R2 storage in bytes above which the weekly drift run fails (r2\_usage\_alert\_gb x 1024^3; spec 008 research R4). |
| uat\_access\_secret\_id | OCID of pons-access-ci in uat-vault, the uat-ci Access token's credentials (never the value). |
| uat\_token\_secret\_id | OCID of server-uat-tunnel-token in uat-vault (never the token). |
| uat\_tunnel\_id | UUID of the permanent uat tunnel. |
| web\_apps | Product => { production, staging }, each { project, hostname, pages\_dev }: the web app projects fabrica deploys to (docs/fabrica/product-addresses.md). |
| zone\_ids | Map of managed domain name to Cloudflare zone id. |
<!-- END_TF_DOCS -->
