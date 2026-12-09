# Off-cloud backup stores on Cloudflare R2 (spec 008 US1, US2). pons writes prod and staging
# backups here, at a different company from the servers. The names must match bootstrap's
# local.r2_backups in bootstrap/cloudflare.tf: each backup key is scoped to its bucket by name and
# reaches pons through the prod vault (pons-r2-backup-prod, pons-r2-backup-staging).
#
# Prod backups are locked for their 30 days (Clarifications Q2): no key, the prod key included,
# can delete or overwrite one before it expires, so pons names every backup uniquely.

module "backups" {
  source = "../../modules/r2"

  account_id = var.cloudflare_account_id
  stores = {
    prod    = { name = "ai-backups-prod", expire_days = 30, lock_days = 30 }
    staging = { name = "ai-backups-staging", expire_days = 7 }
  }
}
