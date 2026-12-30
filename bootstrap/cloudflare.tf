# Cloudflare tokens issued by the bootstrap-only token-creator (FR-018, research.md R9).
# No uat token here: Cloudflare cannot confine a token to uat's own tunnels, Access apps and
# records, so the uat Cloudflare credential is decided in brief 5.

locals {
  cf_account_resource = { "com.cloudflare.api.account.${var.cloudflare_account_id}" = "*" }

  r2_backups = {
    "r2-backup-prod"    = { bucket = "ai-backups-prod", secret_name = "pons-r2-backup-prod" }
    "r2-backup-staging" = { bucket = "ai-backups-staging", secret_name = "pons-r2-backup-staging" }
  }

  cloudflare_tokens = merge(
    {
      # Everyday stacks (global, prod, dev): their zones and account products only.
      "everyday" = [
        {
          permission_groups = var.everyday_account_permissions
          resources         = local.cf_account_resource
        },
        {
          permission_groups = var.everyday_zone_permissions
          resources         = { for z in module.site_domains.zone_ids : "com.cloudflare.api.account.zone.${z}" => "*" }
        },
      ]
      # Read-only token for every everyday plan and drift run, global and prod alike (spec 002
      # FR-020, research.md R6; spec 004 R13: it also reads tunnels, Access and notifications).
      # It reads every zone in the account, so a zone added by hand is seen, and Registrar, so
      # registration settings can be verified. Account-owned, so "all zones" means this account's.
      "global-plan" = [
        {
          permission_groups = var.global_plan_account_permissions
          resources         = local.cf_account_resource
        },
        {
          permission_groups = var.global_plan_zone_permissions
          all_zones         = true
        },
      ]
      # Lets the identity-plan job refresh issued tokens without ever holding the token-creator.
      "bootstrap-plan" = [
        {
          permission_groups = ["Account API Tokens Read"]
          resources         = local.cf_account_resource
        },
      ]
      # Site deploys from fabrica. Cloudflare cannot scope Pages to named projects or to deploys
      # only (plan.md Complexity Tracking; spec 008 research R8). Pages' Git integration is ruled
      # out (spec 008: no dashboard connection), so this token stays.
      "pages-deploy" = [
        {
          permission_groups = ["Pages Write"]
          resources         = local.cf_account_resource
        },
      ]
    },
    {
      for name, b in local.r2_backups : name => [
        {
          permission_groups = ["Workers R2 Storage Bucket Item Write"]
          resources         = { "com.cloudflare.edge.r2.bucket.${var.cloudflare_account_id}_default_${b.bucket}" = "*" }
        },
      ]
    },
  )
}

# The domains list, shared with global and prod (spec 017 research R1, R2): a domain added there is a
# zone the everyday token may manage, with no second list to update.
module "site_domains" {
  source = "../modules/site-domains"

  domains = yamldecode(file("${path.module}/${var.domains_file}"))
}

module "cloudflare_token" {
  source   = "../modules/cloudflare-token"
  for_each = local.cloudflare_tokens

  name       = each.key
  account_id = var.cloudflare_account_id
  policies   = each.value

  permission_group_ids = var.cloudflare_permission_group_ids

  vault_secret = contains(keys(local.r2_backups), each.key) ? {
    compartment_id = module.compartment_env["prod"].id
    vault_id       = module.vault["prod"].vault_id
    key_id         = module.vault["prod"].key_id
    secret_name    = local.r2_backups[each.key].secret_name
    endpoint       = "https://${var.cloudflare_account_id}.r2.cloudflarestorage.com"
    bucket         = local.r2_backups[each.key].bucket
  } : null

  tags = merge(local.tags, { env = "prod" })
}
