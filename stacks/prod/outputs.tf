# Read by later briefs in this stack and by pons. Nothing reads prod across stacks
# (constitution IV); nothing here is secret.

output "vcn_id" {
  description = "OCID of the prod network."
  value       = module.network.vcn_id
}

output "vcn_cidr" {
  description = "IPv4 range of the prod network."
  value       = module.network.vcn_cidr
}

output "subnet_ids" {
  description = "Prod subnet OCIDs by name (app, data)."
  value       = module.network.subnet_ids
}

output "nsg_ids" {
  description = "Prod network security group OCIDs by key (internal, db-client, mysql)."
  value       = module.network.nsg_ids
}

output "nat_gateway_id" {
  description = "OCID of the prod NAT gateway."
  value       = module.network.nat_gateway_id
}

output "service_gateway_id" {
  description = "OCID of the prod service gateway."
  value       = module.network.service_gateway_id
}

output "bastion_id" {
  description = "OCID of the prod break-glass bastion."
  value       = module.network.bastion_id
}

output "bastion_client_cidrs" {
  description = "Addresses currently allowed to open a prod bastion session."
  value       = module.network.bastion_client_cidrs
}

# --- Servers (spec 004): ids and addresses for pons; secrets as vault secret ids only (FR-025).
# Changing any of these needs a linked pons change.

output "server_private_ips" {
  description = "Private IP of each server, by role."
  value       = { for k, s in module.server : k => s.private_ip }
}

output "server_ids" {
  description = "Server OCIDs by role."
  value       = { for k, s in module.server : k => s.id }
}

output "tunnel_ids" {
  description = "Cloudflare tunnel UUIDs by role."
  value       = { for k, t in module.tunnel : k => t.tunnel_id }
}

output "tunnel_token_secret_ids" {
  description = "Vault secret OCIDs of the tunnel tokens by role (never the tokens)."
  value       = { for k, t in module.tunnel : k => t.token_secret_id }
}

output "access_ci_client_id" {
  description = "Client id of the CI Access service token (not secret)."
  value       = module.access.ci_client_id
}

output "access_ci_secret_id" {
  description = "Vault secret OCID of pons-access-ci, the CI Access service token's credentials."
  value       = module.access.ci_secret_id
}

output "alert_topic_id" {
  description = "OCID of the prod-alerts notification topic."
  value       = module.alerts.topic_id
}

output "hostnames" {
  description = "Hostnames by role, then route label."
  value       = { for k, t in module.tunnel : k => t.hostnames }
}

# --- Main database (spec 006): the address and the admin secret's id, never the password (FR-003,
# FR-014). Changing any of these needs a linked pons change.

output "mysql_endpoint" {
  description = "Private address and port of the main database, for pons (apps, Keycloak, Kill Bill)."
  value       = module.mysql.endpoint
}

output "mysql_admin_secret_id" {
  description = "OCID of the prod vault secret pons-mysql-admin; pons reads the value with its own credential."
  value       = module.mysql.admin_secret_id
}

output "mysql_id" {
  description = "OCID of the main database's DB system (proofs; pons's mysqld_exporter)."
  value       = module.mysql.id
}

# --- Media storage (spec 007): names and the endpoint only. The S3 keys are bootstrap's and pons
# reads them from the prod vault (pons-media-prod-s3, pons-media-staging-s3), never from an output
# (FR-004, FR-014). Changing any of these needs a linked pons change.

output "media_buckets" {
  description = "Media bucket per app environment: { prod = \"ai-media-prod\", staging = \"ai-media-staging\" }."
  value       = module.media.bucket_names
}

output "media_s3_endpoint" {
  description = "S3-compatible endpoint of the media buckets (path-style addressing, signing region = the region id)."
  value       = module.media.s3_endpoint
}

output "object_storage_namespace" {
  description = "The tenancy's Object Storage namespace."
  value       = module.media.namespace
}

# --- Monitoring heartbeat (spec 009): the secret id only. The address is a credential and reaches
# pons through the prod vault, never an output (FR-009). Changing this needs a linked pons change.

output "monitoring_heartbeat_secret_id" {
  description = "Vault secret id of the outside heartbeat address (pons-betterstack-heartbeat, JSON {\"url\"}); pons reads the value with its own credential (spec 009)."
  value       = module.monitoring_heartbeat.secret_id
}

# --- Backup heartbeats (spec 013): secret ids only, by job. Each address is a credential (it can
# fake a successful backup) and reaches pons through its own prod vault secret (FR-009). Changing
# this needs a linked pons change.

output "backup_heartbeat_secret_ids" {
  description = "Vault secret ids of the backup heartbeat addresses (pons-betterstack-*, JSON {\"url\"}), by job; pons reads the values with its own credential (spec 013)."
  value       = { for k, m in module.backup_heartbeat : k => m.secret_id }

  # Better Stack's free plan holds 10 heartbeats: the monitoring heartbeat plus the backup checks
  # must fit, or the plan fails here rather than on the invoice (spec 013 FR-015, research R8).
  precondition {
    condition     = 1 + length(local.backup_heartbeats) <= var.betterstack_free_heartbeats
    error_message = "Prod would hold more Better Stack heartbeats than the free plan's betterstack_free_heartbeats (spec 013 FR-015)."
  }
}

# Image registry (spec 015): where fabrica publishes and pons fetches. Tokens are never outputs.
output "registry_host" {
  description = "Registry host for login and fetch (docs/pons/image-registry.md)."
  value       = module.registry.host
}

output "registry_repositories" {
  description = "Full repository path per app: <namespace>/fabrica/<app>."
  value       = module.registry.repositories
}

output "registry_fetch_secret_id" {
  description = "OCID of the prod vault secret pons-registry-fetch (registry login, fetch only); never the token."
  value       = data.oci_vault_secrets.registry_fetch.secrets[0].id
}

# Product APIs (spec 016 research R10): the names pons's Caddy dispatches to each product's production
# and staging Compose projects, and the check the API's health page must pass (docs/pons/ and
# docs/fabrica/product-addresses.md). Names only. Adding a product only adds keys.
output "product_apis" {
  description = "Product => { production, staging, monitor = { url, keyword } }: the API hostnames on the app tunnel and the production API's outside check."
  value = {
    for p, v in module.products.products : p => {
      production = v.api.production
      staging    = v.api.staging
      monitor    = v.monitor
    }
  }

  precondition {
    condition     = contains(keys(var.servers), local.product_server)
    error_message = "Product APIs are served by the ${local.product_server} server, which is not in var.servers (spec 016 research R4)."
  }

  # merge() in module.tunnel would let a product route silently replace a server route of the same
  # label, so a clash fails here instead (data-model.md API route.Rule).
  precondition {
    condition     = length(local.product_route_clashes) == 0
    error_message = "Product route labels already used by a server route: ${join(", ", local.product_route_clashes)}. Choose another product name (docs/runbook.md#product-add)."
  }

  # Better Stack's free plan holds betterstack_free_monitors monitors: prod's site and product monitors
  # plus those prod cannot see must fit, or the plan fails here rather than on the invoice (spec 016
  # FR-010, research R8; data-model.md Monitor budget).
  precondition {
    condition     = length(local.site_checks) + var.betterstack_monitors_elsewhere <= var.betterstack_free_monitors
    error_message = "Outside monitors would be ${length(local.site_checks)} in prod plus ${var.betterstack_monitors_elsewhere} elsewhere = ${length(local.site_checks) + var.betterstack_monitors_elsewhere}, over the Better Stack free plan's ${var.betterstack_free_monitors} (betterstack_free_monitors). Each product adds one (stacks/products.yaml)."
  }
}

locals {
  product_route_clashes = sort(setintersection(
    keys(module.products.api_routes),
    flatten([for role, s in var.servers : concat(keys(s.routes), ["ssh-${role}"])]),
  ))
}

# Sites on any domain (spec 017): the names that reach pons's Caddy without a record of their own
# (docs/pons/hosted-sites.md). Adding a domain only adds a key.
output "site_domains" {
  description = "Domain => names routed to the web proxy on app: *.<domain>, and <domain> itself when routed. A name with its own record is not among them."
  value       = { for d, w in module.site_domains.wildcards : d => concat(["*.${d}"], w.apex ? [d] : []) }

  precondition {
    condition     = length(local.apex_route_clashes) == 0
    error_message = "apex: true in stacks/domains.yaml, but the domain itself is already an exact route in servers.tf: ${join(", ", local.apex_route_clashes)}. Remove one of the two."
  }
}
