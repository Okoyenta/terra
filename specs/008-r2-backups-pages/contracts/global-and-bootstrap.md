# Contract: PR 1 (bootstrap), PR 2 (global), handover, workflows, runbook, scripts

## PR 1 — bootstrap: the read-only token reads R2 and Pages

Title: "Let global plans read R2 buckets and Pages projects (no spend)".

- `global_plan_account_permissions` gains `"Workers R2 Storage Read"` and `"Pages Read"`. The
  existing validation (every group ends in ` Read`) still holds.
- The `pages-deploy` comment in `bootstrap/cloudflare.tf` says Git integration is ruled out (spec
  008). The token is unchanged.
- `tests/invariants.tftest.hcl` asserts that the read token holds both groups and still no write group.
- Fallback (research R4): if the R2 metrics endpoint is unavailable, add `"Account Analytics Read"`
  in this same PR.
- Apply: `identity-apply` after the owner approves. Then a global plan runs clean.

## PR 2 — global: stores, sites, monitors

Title: "Add off-cloud backup stores and Pages sites for www, blog and <label> (no spend)". Labels: none
needed. Nothing data-bearing is destroyed. `a-www` is an unguarded DNS record whose replacement the
PR states.

### Variables (new)

| Name | Type | Default | Validation |
|---|---|---|---|
| `blog_2_label` | string | — (owner value) | `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$`; not `www`, `blog`, `@`, an existing record name, or a `records_owned_elsewhere` name |
| `r2_usage_alert_gb` | number | 8 | whole, 1–10 |
| `site_monitors_enabled` | bool | false | — |

### Outputs (new)

| Name | Consumer |
|---|---|
| `r2_buckets` | pons backup jobs: `{ prod = "ai-backups-prod", staging = "ai-backups-staging" }` |
| `r2_endpoint` | pons (it is also in each vault secret) |
| `pages_projects` | fabrica deploy workflows: `{ site = { name, subdomain, hostname }, blog-1 = …, blog-2 = … }` |
| `r2_usage_alert_bytes` | `drift.yml` usage check |

### DNS

- `a-www` is removed from `domain_appliedintelligent_com.tf`.
- `domains.tf` merges `{ "cname-<label>" = { name = <hostname>, type = "CNAME", content =
  <subdomain>, proxied = true, ttl = 1 } }` for each site into the zone's records.
- `module.dns` depends on `module.pages`, so each domain is attached before its record exists
  (research R7).

### Workflows

- `plan.yml`: the guard step runs for `prod` and `global`. For global it matches only addresses
  containing `cloudflare_r2_bucket` or `cloudflare_pages_project`, with the same label, messages and
  runbook `allow-destroy`.
- `drift.yml`: for global, whenever `init` succeeded and whatever the plan's exit code, `scripts/r2-usage.sh` runs with
  `CLOUDFLARE_READ_TOKEN`, the account id, and the threshold from `terraform output -raw
  r2_usage_alert_bytes`. It exits 0 under the threshold. At or over the threshold it exits 1, and
  the job opens or updates the issue `R2 storage above <n> GB (runbook r2-usage)`. It prints totals
  only: bytes and GB per bucket. If the output does not exist yet (merged, not applied), the step
  prints a notice and is skipped.

### Handover

- **pons**: reads `pons-r2-backup-prod` and `pons-r2-backup-staging` (unchanged). Prod backups must
  have unique object names: a lock refuses overwrite with HTTP 409. Encryption before upload and the
  backup heartbeat are pons's. The linked pons change is the backup jobs.
- **fabrica**: deploys with `wrangler pages deploy <dir> --project-name <name> --branch main` using
  the deploy token in its CI secrets and the project names from `pages_projects`. The linked fabrica
  change is the deploy workflows.

## Runbook entries (`docs/runbook.md`)

| Anchor | Severity | Content |
|---|---|---|
| `r2-usage` | WARNING | Find which store grew; check pons's naming and frequency; shorten `expire_days` (one input) or compress; or record an ADR to pay (price per GB-month, R13). |
| `backup-restore` | — | List and download a backup with the owner's credential; prod backups cannot be deleted for 30 days; early removal means changing `lock_days` by PR first. |
| `backup-key-rotate` | — | `apply.yml` rotate-now on bootstrap's token address; the vault secret updates; pons picks it up; the old token is revoked by the replacement. |
| `site-down` (extended) | CRITICAL | For a Pages site: check the latest deployment, the domain status, and Cloudflare status; redeploy the last good build from fabrica. |
| `pages-deploy-rotate` | — | Rotate the token in bootstrap; copy `pages_deploy_token` into fabrica's CI secrets; re-run a deploy. |
| `pages-domain-pending` | — | A domain stuck pending: check that the CNAME exists and is proxied and that no other record sits at the name; re-run the apply. |

## Scripts

| Script | Who | What |
|---|---|---|
| `scripts/r2-usage.sh` | drift job | Sum stored bytes and compare with the threshold (research R4). Needs `curl`, `jq`. |
| `scripts/backup-proof.sh` | owner | Key confinement, lock, anonymous refusal, each token's policy read back with the bootstrap-plan read token, marker objects (research R11). Keys only in memory. |
| `scripts/pages-proof.sh` | owner | Test page per site, HTTPS and redirect, token refused outside Pages (research R11). |

## Proof record

`docs/proofs/0008-r2-backups-pages.md` records:

- the two script tables;
- the rules read back;
- the day-8 and day-31 expiry checks;
- the domain statuses;
- a re-plan of global showing no change.

The record also closes spec 001's deferred R2 key-confinement proof.
