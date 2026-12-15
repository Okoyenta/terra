locals {
  # Who holds each credential (data-model.md Identity.holder, Cloudflare token.delivery).
  key_consumers = {
    "terraform-ci"                 = "GitHub environment everyday-apply"
    "terraform-ci-plan"            = "GitHub environment everyday-plan"
    "terraform-identity"           = "GitHub environment identity-apply"
    "terraform-identity-plan"      = "GitHub environment identity-plan"
    "terraform-uat"                = "GitHub environment uat"
    "dev-operator"                 = "GitHub environment dev-operator"
    "pons"                         = "pons GitHub environments staging, prod, shared"
    "pons-uat-dev"                 = "pons GitHub environments uat, dev"
    "app-storage-prod"             = "prod vault secret pons-media-prod-s3"
    "app-storage-staging"          = "prod vault secret pons-media-staging-s3"
    "alert-mail"                   = "prod vault secret pons-alert-mail-smtp"
    "registry-publish"             = "prod vault secret registry-publish, copied by the owner into fabrica"
    "registry-fetch"               = "prod vault secret pons-registry-fetch"
    "registry-cleanup"             = "GitHub environment registry-cleanup"
    "cloudflare:everyday"          = "GitHub environment everyday-apply"
    "cloudflare:global-plan"       = "GitHub environments everyday-plan and everyday-apply"
    "cloudflare:bootstrap-plan"    = "GitHub environment identity-plan"
    "cloudflare:pages-deploy"      = "fabrica CI secrets"
    "cloudflare:r2-backup-prod"    = "prod vault secret pons-r2-backup-prod"
    "cloudflare:r2-backup-staging" = "prod vault secret pons-r2-backup-staging"
  }
}

# Contract: specs/001-bootstrap-change-pipeline/contracts/bootstrap-outputs.md.
# Other stacks find compartments and vaults by name and never read this state.

output "compartment_ids" {
  description = "Compartment OCIDs keyed ai, prod, uat, dev, terraform."
  value = merge(
    { ai = module.compartment_ai.id, terraform = module.compartment_terraform.id },
    { for env, c in module.compartment_env : env => c.id },
  )
}

output "vault_ids" {
  description = "Vault OCIDs keyed by environment."
  value       = { for env, v in module.vault : env => v.vault_id }
}

output "state_buckets" {
  description = "State store bucket names keyed stacks, bootstrap, uat."
  value       = { for k, s in module.state_store : k => s.name }
}

output "pons_secret_ids" {
  description = "Vault secret OCIDs (ids only, never values) that pons reads."
  value = {
    media_prod_s3     = module.identity["app-storage-prod"].secret_id
    media_staging_s3  = module.identity["app-storage-staging"].secret_id
    r2_backup_prod    = module.cloudflare_token["r2-backup-prod"].secret_id
    r2_backup_staging = module.cloudflare_token["r2-backup-staging"].secret_id
    alert_mail_smtp   = module.identity["alert-mail"].smtp_secret_id
  }
}

output "everyday_cloudflare_token" {
  description = "Everyday Cloudflare token; the owner copies it into GitHub environment everyday-apply."
  value       = module.cloudflare_token["everyday"].value
  sensitive   = true
}

output "global_plan_cloudflare_token" {
  description = "Read-only Cloudflare token; the owner copies it into everyday-plan (CLOUDFLARE_API_TOKEN, CLOUDFLARE_READ_TOKEN) and everyday-apply (CLOUDFLARE_READ_TOKEN)."
  value       = module.cloudflare_token["global-plan"].value
  sensitive   = true
}

output "bootstrap_plan_cloudflare_token" {
  description = "Read-only Cloudflare token; the owner copies it into GitHub environment identity-plan."
  value       = module.cloudflare_token["bootstrap-plan"].value
  sensitive   = true
}

output "pages_deploy_token" {
  description = "Pages deploy token; the owner copies it into fabrica's CI secrets."
  value       = module.cloudflare_token["pages-deploy"].value
  sensitive   = true
}

output "key_inventory" {
  description = "Every key and token bootstrap manages: identity, kind, consumer, created and rotate-by dates (FR-030)."
  value = concat(
    flatten([for name, i in module.identity : [for k in i.keys : merge(k, { identity = name, consumer = local.key_consumers[name] })]]),
    [for name, t in module.cloudflare_token : {
      identity  = "cloudflare"
      consumer  = local.key_consumers["cloudflare:${name}"]
      kind      = "cloudflare-account-token"
      name      = "terra-${name}"
      created   = t.created
      rotate_by = t.rotate_by
    }],
  )
}

output "identity_policies" {
  description = "Policy statements per identity, for review and the scope proof."
  value       = { for name, i in module.identity : name => i.policy_statements }
}
