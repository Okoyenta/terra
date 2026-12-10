# r2

Private off-cloud backup stores on Cloudflare R2 (spec 008). Every store is a Standard-class bucket
with its public `r2.dev` URL declared off and no custom domain. Each store has one lifecycle rule:
it deletes every object a set number of days after upload and abandons uploads left unfinished. A
store can also be locked so that no object is deleted or overwritten before a set age. Prod's lock
lasts as long as its expiry, so pons must name every backup uniquely.

The module creates no key: the backup keys are bootstrap's Cloudflare tokens, one per bucket with
object rights only, delivered to pons through the prod vault. R2 buckets take no tags (spec 008
FR-019): the store's key (`prod` or `staging`) and its name say which environment it serves.
Rule ages are in seconds in the provider; inputs are days.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | ~> 1.15.0 |
| cloudflare | >= 5.30 |

## Providers

| Name | Version |
| ---- | ------- |
| cloudflare | 5.30.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [cloudflare_r2_bucket.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/r2_bucket) | resource |
| [cloudflare_r2_bucket_lifecycle.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/r2_bucket_lifecycle) | resource |
| [cloudflare_r2_bucket_lock.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/r2_bucket_lock) | resource |
| [cloudflare_r2_managed_domain.this](https://registry.terraform.io/providers/cloudflare/cloudflare/latest/docs/resources/r2_managed_domain) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| account\_id | Cloudflare account that owns the stores. | `string` | n/a | yes |
| stores | Backup stores keyed by the app environment they serve (data-model.md Backup store.key, .name, .expire\_days, .lock\_days, .abort\_upload\_days). | <pre>map(object({<br/>    name              = string<br/>    expire_days       = number<br/>    lock_days         = optional(number)<br/>    abort_upload_days = optional(number, 7)<br/>  }))</pre> | n/a | yes |
| location | Location hint for new stores; honoured only when a bucket name is first created (research R1). | `string` | `"weur"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| bucket\_names | Map of store key (prod, staging) to bucket name. |
| endpoint | The account's S3-compatible R2 endpoint. |
| retention | Map of store key to its expiry and lock days (lock\_days null when unlocked). |
<!-- END_TF_DOCS -->
