# The dev stack (spec 010): one server for the owner's coding tools and agents, in its own network
# with no path to prod. It only wires prod's modules together, unchanged (constitution V), and reads
# only global's outputs; nothing reads this stack's state (constitution IV). Everything per server
# derives from var.servers (servers.tf).
#
# Whether the server is running or stopped is not configuration (constitution I): the server module
# never sets the instance's `state`, so no plan proposes to start or stop it (research R1). It is
# changed only by dev.yml (start/stop buttons, the 22:00 UTC stop) through scripts/dev-power.sh, and
# apply.yml stops a newly created server once its first boot is done (research R2).
locals {
  tags = {
    env   = "dev"
    stack = "dev"
  }

  compartment_id = data.oci_identity_compartments.dev.compartments[0].id
  zone_name      = "appliedintelligent.com"
  zone_id        = data.terraform_remote_state.global.outputs.zone_ids[local.zone_name]

  ssh_public_keys = var.ssh_public_keys != null ? var.ssh_public_keys : [
    for f in sort(fileset("${path.module}/keys", "*.pub")) : trimspace(file("${path.module}/keys/${f}"))
  ]

  availability_domains = sort([for ad in data.oci_identity_availability_domains.this.availability_domains : ad.name])

  vault = {
    compartment_id = local.compartment_id
    vault_id       = data.oci_kms_vaults.dev.vaults[0].id
    key_id         = data.oci_kms_keys.secrets.keys[0].id
  }
}

# Compartments are found by name, never by a hard-coded OCID (spec 003 research R8).
data "oci_identity_compartments" "ai" {
  compartment_id = var.tenancy_ocid
  name           = "ai"
  state          = "ACTIVE"
}

data "oci_identity_compartments" "dev" {
  compartment_id = data.oci_identity_compartments.ai.compartments[0].id
  name           = "dev"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(self.compartments) == 1
      error_message = "Expected exactly one active ai/dev compartment (bootstrap)."
    }
  }
}

data "oci_identity_availability_domains" "this" {
  compartment_id = local.compartment_id
}

# The dev vault and its key, created by bootstrap, found by name (spec 004 research R4).
data "oci_kms_vaults" "dev" {
  compartment_id = local.compartment_id

  filter {
    name   = "display_name"
    values = ["dev-vault"]
  }

  filter {
    name   = "state"
    values = ["ACTIVE"]
  }

  lifecycle {
    postcondition {
      condition     = length(self.vaults) == 1
      error_message = "Expected exactly one active dev-vault in ai/dev (bootstrap)."
    }
  }
}

data "oci_kms_keys" "secrets" {
  compartment_id      = local.compartment_id
  management_endpoint = data.oci_kms_vaults.dev.vaults[0].management_endpoint

  filter {
    name   = "display_name"
    values = ["dev-secrets-key"]
  }

  lifecycle {
    postcondition {
      condition     = length(self.keys) == 1
      error_message = "Expected exactly one dev-secrets-key in dev-vault (bootstrap)."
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

# Prod's network module, unchanged: its own NAT gateway (one per VCN works, settled 2026-12-08),
# service gateway, no internet gateway, no peering, a closed bastion (spec 010 FR-001, research R7).
module "network" {
  source = "../../modules/network"

  env            = "dev"
  compartment_id = local.compartment_id
  cidr           = "10.30.0.0/16"
  subnets = {
    dev = { cidr = "10.30.1.0/24" }
  }
  bastion_subnet_key = "dev"

  # Closed: 192.0.2.1 is a documentation address nobody can use (RFC 5737), as prod.
  bastion_client_cidrs = ["192.0.2.1/32"]

  tags = local.tags
}

# --- Alerting topic, Access, tunnel and the server (spec 010 FR-005, FR-006, FR-015, FR-016) -----

# Low priority: dev alarms never go to prod-alerts or uat-alerts.
module "alerts" {
  source = "../../modules/alert-topic"

  name           = "dev-alerts"
  compartment_id = local.compartment_id
  email          = var.alert_email
  tags           = local.tags
}

# dev-people (owner's email) and dev-ci (pons's service token, stored as pons-access-ci in dev-vault).
module "access" {
  source = "../../modules/access"

  env         = "dev"
  account_id  = var.cloudflare_account_id
  owner_email = var.alert_email
  vault       = local.vault
  tags        = local.tags
}

module "tunnel" {
  source   = "../../modules/tunnel"
  for_each = var.servers

  env        = "dev"
  role       = each.key
  account_id = var.cloudflare_account_id
  zone_id    = local.zone_id
  zone_name  = local.zone_name
  # SSH through Access for the owner and pons; the coding interface (from servers.tf) owner only.
  routes = merge(each.value.routes, {
    "ssh-${each.key}" = { service = "ssh://localhost:22", access = "people-and-ci" }
  })
  access_policy_ids = module.access.policy_ids
  vault             = local.vault
  alert_email       = var.alert_email
  # The tunnel disconnects every time dev is stopped on purpose: no down alert (spec 010 FR-016).
  alert_on_down = false
  tags          = local.tags
}

module "server" {
  source   = "../../modules/server"
  for_each = var.servers

  env                 = "dev"
  role                = each.key
  compartment_id      = local.compartment_id
  availability_domain = local.availability_domains[var.availability_domain_offset % length(local.availability_domains)]
  ocpus               = each.value.ocpus
  memory_gb           = each.value.memory_gb
  boot_gb             = each.value.boot_gb
  subnet_id           = module.network.subnet_ids[each.value.subnet]
  # internal only (its egress); never db-client: dev has no database to reach (constitution IV).
  nsg_ids         = [module.network.nsg_ids["internal"]]
  ssh_public_keys = local.ssh_public_keys
  region          = var.region
  token_secret_id = module.tunnel[each.key].token_secret_id
  alarm_topic_id  = module.alerts.topic_id
  tags            = local.tags
}
