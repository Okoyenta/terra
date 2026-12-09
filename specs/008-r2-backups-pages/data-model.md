# Data Model: Off-cloud Backups and Sites (spec 008)

## Backup store (`modules/r2`, `stores` map entry)

| Field | Type | Rule |
|---|---|---|
| key | string | `prod` or `staging`: the app environment the store serves |
| `name` | string | `^ai-[a-z0-9-]+-(prod\|staging)$`, 3–63 characters; must equal bootstrap's bucket name (`ai-backups-prod`, `ai-backups-staging`) |
| `expire_days` | number | whole, 1–365; prod 30, staging 7 (FR-003) |
| `lock_days` | number or null | null, or whole, 1 to `expire_days`; prod 30, staging null (FR-009, research R2) |
| `abort_upload_days` | number | whole, 1–30; 7 on both (FR-004) |

Fixed by the module, not inputs: `storage_class = "Standard"`, `location` (module input, default
`weur`), `r2.dev` URL disabled, no custom domain, no CORS, no event notifications.

**Derived resources per store**: one bucket; one lifecycle with one rule (`id = "expire"`, prefix
`""`, delete at `expire_days × 86400` s, abort uploads at `abort_upload_days × 86400` s); one lock
with one rule (`id = "retain"`, prefix `""`, `Age`, `lock_days × 86400` s) only when `lock_days` is
set; one managed-domain setting with `enabled = false`.

**Lifecycle of a backup object** (prod): uploaded by pons with a unique name → locked (delete and
overwrite refused, HTTP 409) → day 30: lock met → deleted by the expiry rule at its next run (within
about a day). Staging: uploaded → may be deleted by its key at any time → deleted on day 7.

## Backup key (existing, bootstrap; unchanged)

| Field | Value |
|---|---|
| token | `terra-r2-backup-prod` / `terra-r2-backup-staging`, "Workers R2 Storage Bucket Item Write" on one bucket |
| delivery | prod vault secret `pons-r2-backup-prod` / `pons-r2-backup-staging`: JSON `{access_key_id, secret_access_key, endpoint, bucket}` |
| reader | pons's identity only |
| rotation | yearly via `time_rotating`, or at once via `apply.yml` rotate-now (runbook `backup-key-rotate`) |

## Site (`modules/pages`, `sites` map entry)

| Field | Type | Rule |
|---|---|---|
| key | string | project name: `site`, `blog-1`, `blog-2`; `^[a-z0-9][a-z0-9-]{0,57}$` |
| `hostname` | string | a lower-case hostname inside the zone; `www.appliedintelligent.com`, `blog.appliedintelligent.com`, `<blog_2_label>.appliedintelligent.com` |
| `production_branch` | string | default `main` |

Fixed by the module: no `source` (Direct Upload only), no `build_config`, no `deployment_configs`.

**Derived per site**: one project; one custom domain; in global, one proxied CNAME
`<hostname> → <subdomain>` (record key `cname-<label>`) and one uptime monitor.

**Lifecycle of a site**: project created (empty, domain pending) → CNAME created → domain active,
certificate issued → first deploy by fabrica's CI (or the proof's test page) → monitor turned on
(`site_monitors_enabled = true`).

## Site-deploy token (existing, bootstrap; unchanged)

"Pages Write" on the account, `terra-pages-deploy`; delivered by the owner copying bootstrap's
sensitive output `pages_deploy_token` into fabrica's CI secrets; accepted gap: reaches every Pages
project (Q3).

## R2 usage check

| Field | Value |
|---|---|
| source | sum of Standard-class stored bytes of every R2 bucket in the account (research R4) |
| threshold | `r2_usage_alert_gb` (global variable, default 8, whole 1–10) → output `r2_usage_alert_bytes` |
| schedule | weekly, inside `drift.yml` after the global plan |
| severity | WARNING |
| destination | failed run (GitHub email) + issue `R2 storage above <n> GB (runbook r2-usage)` |

## Site monitor (existing `modules/uptime-monitor`)

One per site hostname, `role = site`, `env = prod`, `stack = global`; `https://<host>/` every 3
minutes; severity CRITICAL; runbook `site-down`; paused until `site_monitors_enabled = true`.

## Relationships

```text
bootstrap token terra-r2-backup-<env> ──scoped to──▶ store ai-backups-<env> ◀── module r2 (global)
        └──written to──▶ prod vault secret pons-r2-backup-<env> ──read by──▶ pons
bootstrap token terra-pages-deploy ──copied by owner──▶ fabrica CI ──deploys──▶ project (module pages)
project ──domain──▶ hostname ◀── CNAME (module dns) ; hostname ◀── monitor (module uptime-monitor)
drift.yml ──reads──▶ R2 usage (read token) ──compares──▶ output r2_usage_alert_bytes
```
