# Contract: `modules/r2` and `modules/pages`

Both modules configure no provider (constitution V); the caller passes the `cloudflare` provider.
Every variable has a type, a description and, where a mistake is costly, a validation.

## `modules/r2`

### Inputs

| Name | Type | Default | Validation |
|---|---|---|---|
| `account_id` | string | — | 32 hex characters |
| `stores` | map(object({ name = string, expire_days = number, lock_days = optional(number), abort_upload_days = optional(number, 7) })) | — | at least one; keys in {`prod`, `staging`}, each name ending in `-<key>`; names `^ai-[a-z0-9-]+-(prod\|staging)$` and unique; `expire_days` whole 1–365; `lock_days` null or whole 1..`expire_days`; `abort_upload_days` whole 1–30 |
| `location` | string | `"weur"` | one of `apac`, `eeur`, `enam`, `weur`, `wnam`, `oc` |

### Outputs

| Name | Value |
|---|---|
| `bucket_names` | map key → bucket name |
| `endpoint` | `https://<account_id>.r2.cloudflarestorage.com` |
| `retention` | map key → `{ expire_days, lock_days }` (for the proof and README) |

No output carries a credential.

### Guarantees (asserted by `tests/r2.tftest.hcl`, mocked provider, plan only)

1. Each store is a bucket with `storage_class = "Standard"` and no custom domain.
2. Each store has a `cloudflare_r2_managed_domain` with `enabled = false`.
3. Each lifecycle has exactly one enabled rule over prefix `""`, deleting at `expire_days × 86400` s
   and aborting uploads at `abort_upload_days × 86400` s.
4. A lock exists only for stores with `lock_days`, with one enabled `Age` rule over prefix `""` of
   `lock_days × 86400` s.
5. `lock_days > expire_days`, a bad name, a day count of 0, an unknown key, or a key whose name has
   the other suffix fails validation.

## `modules/pages`

### Inputs

| Name | Type | Default | Validation |
|---|---|---|---|
| `account_id` | string | — | 32 hex characters |
| `sites` | map(object({ hostname = string, production_branch = optional(string, "main") })) | — | at least one; keys `^[a-z0-9][a-z0-9-]{0,57}$`; hostnames lower-case, unique |

### Outputs

| Name | Value |
|---|---|
| `projects` | map key → `{ name, subdomain, hostname }` (subdomain is the real `*.pages.dev`) |

### Guarantees (asserted by `tests/pages.tftest.hcl`)

1. One project per site, with no `source` block (Direct Upload only), and `production_branch` set.
2. One `cloudflare_pages_domain` per site, naming its project and hostname.
3. No `build_config` or `deployment_configs` set by the module. Both are optional and computed,
   so a plan shows them as unknown either way; this guarantee is checked in review, not by a test.
4. Duplicate hostnames fail validation.
