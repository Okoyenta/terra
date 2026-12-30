# The prod stack (specs 003, 004). It only wires modules together; nothing reads this stack's state
# (constitution IV). Every server and everything per server derives from var.servers (servers.tf).
locals {
  tags = {
    env   = "prod"
    stack = "prod"
  }

  compartment_id = data.oci_identity_compartments.prod.compartments[0].id
  zone_name      = "appliedintelligent.com"
  zone_id        = data.terraform_remote_state.global.outputs.zone_ids[local.zone_name]

  ssh_public_keys = var.ssh_public_keys != null ? var.ssh_public_keys : [
    for f in sort(fileset("${path.module}/keys", "*.pub")) : trimspace(file("${path.module}/keys/${f}"))
  ]

  availability_domains = sort([for ad in data.oci_identity_availability_domains.this.availability_domains : ad.name])

  vault = {
    compartment_id = local.compartment_id
    vault_id       = data.oci_kms_vaults.prod.vaults[0].id
    key_id         = data.oci_kms_keys.secrets.keys[0].id
  }

  # Public hostname => its outside check: one per public route, with the route's own check settings
  # where it has them (spec 014 research R4). Derived from the servers list, like the tunnels.
  # Each product's production API joins them (spec 016 R7). Its staging API and web apps get none:
  # the constitution X exception (research R9, plan.md Complexity Tracking).
  site_checks = merge(concat([
    for role, s in var.servers : {
      for label, r in s.routes :
      # A null setting takes the module's default (spec 004's check of /).
      (label == "@" ? local.zone_name : "${label}.${local.zone_name}") => {
        role          = role
        path          = try(r.monitor.path, null)
        keyword       = try(r.monitor.keyword, null)
        runbook_entry = try(r.monitor.runbook_entry, null)
      }
      if r.access == "public"
    }
    ], [{
      for h, m in module.products.api_monitors : h => merge(m, { role = local.product_server })
  }])...)
}

# Compartments are found by name, never by a hard-coded OCID (spec 003 research R8).
data "oci_identity_compartments" "ai" {
  compartment_id = var.tenancy_ocid
  name           = "ai"
  state          = "ACTIVE"
}

data "oci_identity_compartments" "prod" {
  compartment_id = data.oci_identity_compartments.ai.compartments[0].id
  name           = "prod"
  state          = "ACTIVE"
}

data "oci_identity_availability_domains" "this" {
  compartment_id = local.compartment_id
}

# The prod vault and its key, created by bootstrap, found by name (spec 004 research R4).
data "oci_kms_vaults" "prod" {
  compartment_id = local.compartment_id

  filter {
    name   = "display_name"
    values = ["prod-vault"]
  }

  filter {
    name   = "state"
    values = ["ACTIVE"]
  }

  lifecycle {
    postcondition {
      condition     = length(self.vaults) == 1
      error_message = "Expected exactly one active prod-vault in ai/prod (bootstrap)."
    }
  }
}

data "oci_kms_keys" "secrets" {
  compartment_id      = local.compartment_id
  management_endpoint = data.oci_kms_vaults.prod.vaults[0].management_endpoint

  filter {
    name   = "display_name"
    values = ["prod-secrets-key"]
  }

  lifecycle {
    postcondition {
      condition     = length(self.keys) == 1
      error_message = "Expected exactly one prod-secrets-key in prod-vault (bootstrap)."
    }
  }
}

# global's outputs, the one allowed cross-stack read (constitution IV): the zone id.
data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

data "terraform_remote_state" "global" {
  backend = "oci"

  config = {
    bucket              = "terraform-state"
    key                 = "stacks/global/terraform.tfstate"
    namespace           = data.oci_objectstorage_namespace.this.namespace
    region              = var.region
    config_file_profile = var.oci_profile
  }
}

module "network" {
  source = "../../modules/network"

  env            = "prod"
  compartment_id = local.compartment_id
  cidr           = "10.10.0.0/16"
  subnets = {
    app  = { cidr = "10.10.1.0/24" }
    data = { cidr = "10.10.2.0/24" }
  }

  # Closed: 192.0.2.1 is a documentation address nobody can use (RFC 5737). During an incident the
  # owner sets their own /32 here by PR and reverts it afterwards (runbook bastion-break-glass).
  bastion_client_cidrs = ["192.0.2.1/32"]

  tags = local.tags
}

# --- Alerting topic, Access and the servers (spec 004) -------------------------------------------

module "alerts" {
  source = "../../modules/alert-topic"

  name           = "prod-alerts"
  compartment_id = local.compartment_id
  email          = var.alert_email
  tags           = local.tags
}

module "access" {
  source = "../../modules/access"

  env         = "prod"
  account_id  = var.cloudflare_account_id
  owner_email = var.alert_email
  vault       = local.vault
  tags        = local.tags
}

module "tunnel" {
  source   = "../../modules/tunnel"
  for_each = var.servers

  env        = "prod"
  role       = each.key
  account_id = var.cloudflare_account_id
  zone_id    = local.zone_id
  zone_name  = local.zone_name
  # Every server is reachable over SSH through Access, by the owner and by CI. The product server
  # also carries each product's two public API routes (spec 016 research R4); a product label that
  # equals a server route fails the plan (output product_apis), so merge never hides one.
  routes = merge(
    each.value.routes,
    each.key == local.product_server ? module.products.api_routes : {},
    { "ssh-${each.key}" = { service = "ssh://localhost:22", access = "people-and-ci" } },
  )
  # Unused names of every listed domain, on the web server only (spec 017).
  wildcards         = each.key == local.product_server ? local.site_wildcards : {}
  access_policy_ids = module.access.policy_ids
  vault             = local.vault
  alert_email       = var.alert_email
  tags              = local.tags
}

module "server" {
  source   = "../../modules/server"
  for_each = var.servers

  env                 = "prod"
  role                = each.key
  compartment_id      = local.compartment_id
  availability_domain = local.availability_domains[var.availability_domain_offset % length(local.availability_domains)]
  ocpus               = each.value.ocpus
  memory_gb           = each.value.memory_gb
  boot_gb             = each.value.boot_gb
  subnet_id           = module.network.subnet_ids[each.value.subnet]
  # Every server joins internal (which carries its egress); app and workers also db-client (spec 003).
  nsg_ids = concat(
    [module.network.nsg_ids["internal"]],
    each.value.db_client ? [module.network.nsg_ids["db-client"]] : [],
  )
  ssh_public_keys = local.ssh_public_keys
  region          = var.region
  token_secret_id = module.tunnel[each.key].token_secret_id
  alarm_topic_id  = module.alerts.topic_id
  tags            = local.tags
}

# Outside checks of the public addresses, each paused until its own switch is on (spec 004 FR-022;
# spec 014 FR-006, FR-008).
module "site_monitors" {
  source = "../../modules/uptime-monitor"

  hostnames = local.site_checks
  enabled   = var.site_monitors_enabled
  tags      = local.tags
}
