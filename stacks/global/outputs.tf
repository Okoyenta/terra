# Contract: specs/002-global-budget-domains/contracts/global-outputs.md. Other stacks read these
# through terraform_remote_state; nothing here is secret.

output "budget_id" {
  description = "OCID of the tenancy budget."
  value       = module.budget.budget_id
}

output "zone_ids" {
  description = "Map of managed domain name to Cloudflare zone id."
  value       = { for d, m in module.dns : d => m.zone_id }
}

output "domain_names" {
  description = "Sorted list of managed domain names."
  value       = module.domains.domain_names
}

# The permanent uat pieces (spec 005 research R1). Ids only; the uat stack finds them by name.
output "uat_tunnel_id" {
  description = "UUID of the permanent uat tunnel."
  value       = module.uat_tunnel.tunnel_id
}

output "uat_token_secret_id" {
  description = "OCID of server-uat-tunnel-token in uat-vault (never the token)."
  value       = module.uat_tunnel.token_secret_id
}

output "uat_access_secret_id" {
  description = "OCID of pons-access-ci in uat-vault, the uat-ci Access token's credentials (never the value)."
  value       = module.uat_access.ci_secret_id
}

# Off-cloud backups (spec 008; contracts/global-and-bootstrap.md). Names only: the backup keys are
# bootstrap's vault secrets.
output "r2_buckets" {
  description = "Backup store names keyed prod and staging, for pons's backup jobs."
  value       = module.backups.bucket_names
}

output "r2_endpoint" {
  description = "The account's S3-compatible R2 endpoint (also in each pons-r2-backup-* vault secret)."
  value       = module.backups.endpoint
}

output "r2_usage_alert_bytes" {
  description = "Total R2 storage in bytes above which the weekly drift run fails (r2_usage_alert_gb x 1024^3; spec 008 research R4)."
  value       = var.r2_usage_alert_gb * 1024 * 1024 * 1024
}

# Product web apps (spec 016 research R10): what fabrica deploys to, with the Pages token it already
# holds. Names only, no credential.
output "web_apps" {
  description = "Product => { production, staging }, each { project, hostname, pages_dev }: the web app projects fabrica deploys to (docs/fabrica/product-addresses.md)."
  value = {
    for p, v in module.products.products : p => {
      for env in ["production", "staging"] : env => {
        project   = v.project[env]
        hostname  = v.web[env]
        pages_dev = module.web_apps.projects[v.project[env]].subdomain
      }
    }
  }

  # A product's four names must be free: not an adopted record, an alert mail record or another
  # stack's tunnel name (spec 016 FR-011, US5 scenario 2). Otherwise a second record would be added
  # at a name in use, or a tunnel name would be served by Pages.
  precondition {
    condition     = length(local.product_name_clashes) == 0
    error_message = "Product names already taken in ${local.products_zone}: ${join(", ", local.product_name_clashes)}. Choose another product name (docs/runbook.md#product-add)."
  }
}

locals {
  product_name_clashes = sort(setintersection(
    [for l in module.products.labels : "${l}.${local.products_zone}"],
    setunion(
      [for r in values(local.domain_appliedintelligent_com.records) : r.name],
      [for r in values(module.alert_mail.dns_records) : r.name],
      keys(local.domain_appliedintelligent_com.records_owned_elsewhere),
    ),
  ))
}
