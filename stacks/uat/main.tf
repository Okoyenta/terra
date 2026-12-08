# The uat stack (spec 005): a throwaway copy of prod's network and server, built from prod's own
# modules unchanged, in ai/uat. It holds no Cloudflare provider and reads no other stack's state
# (FR-007, FR-011): the permanent uat tunnel token and the uat-alerts topic come from global's
# uat.tf and are found here by name. Created by uat.yml, destroyed by uat.yml or uat-reaper.yml.
locals {
  tags = {
    env        = "uat"
    stack      = "uat"
    created_at = time_static.created_at.rfc3339
  }

  compartment_id = data.oci_identity_compartments.uat.compartments[0].id

  ssh_public_keys = var.ssh_public_keys != null ? var.ssh_public_keys : [
    for f in sort(fileset("${path.module}/keys", "*.pub")) : trimspace(file("${path.module}/keys/${f}"))
  ]

  alert_topic_id = data.oci_ons_notification_topics.uat_alerts.notification_topics[0].topic_id

  availability_domains = sort([for ad in data.oci_identity_availability_domains.this.availability_domains : ad.name])
}

# When this uat was made, for people and the handover. The reaper does not trust it: it judges age
# from OCI's own creation time, which a branch cannot rewrite (research R6).
resource "time_static" "created_at" {}

# Compartments are found by name, never by a hard-coded OCID (spec 003 research R8).
data "oci_identity_compartments" "ai" {
  compartment_id = var.tenancy_ocid
  name           = "ai"
  state          = "ACTIVE"
}

data "oci_identity_compartments" "uat" {
  compartment_id = data.oci_identity_compartments.ai.compartments[0].id
  name           = "uat"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(self.compartments) == 1
      error_message = "Expected exactly one active ai/uat compartment (bootstrap)."
    }
  }
}

data "oci_identity_availability_domains" "this" {
  compartment_id = local.compartment_id
}

# Written by global's uat.tf (spec 005 research R1); read here as metadata only (research R3).
data "oci_vault_secrets" "tunnel_token" {
  compartment_id = local.compartment_id
  name           = "server-uat-tunnel-token"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(self.secrets) == 1
      error_message = "Expected exactly one active server-uat-tunnel-token in ai/uat; apply global (spec 005 PR 2) first."
    }
  }
}

data "oci_vault_secrets" "access_ci" {
  compartment_id = local.compartment_id
  name           = "pons-access-ci"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(self.secrets) == 1
      error_message = "Expected exactly one active pons-access-ci in ai/uat; apply global (spec 005 PR 2) first."
    }
  }
}

data "oci_ons_notification_topics" "uat_alerts" {
  compartment_id = local.compartment_id
  name           = "uat-alerts"
  state          = "ACTIVE"

  lifecycle {
    postcondition {
      condition     = length(self.notification_topics) == 1
      error_message = "Expected exactly one active uat-alerts topic in ai/uat; apply global (spec 005 PR 2) first."
    }
  }
}

# Prod's network module, unchanged: its own NAT gateway (the tenancy's NAT limit is 3), service
# gateway, no internet gateway, no peering, a closed bastion (spec 005 FR-008, research R4).
module "network" {
  source = "../../modules/network"

  env            = "uat"
  compartment_id = local.compartment_id
  cidr           = "10.20.0.0/16"
  subnets = {
    uat = { cidr = "10.20.1.0/24" }
  }
  bastion_subnet_key = "uat"

  # Closed: 192.0.2.1 is a documentation address nobody can use (RFC 5737), as prod.
  bastion_client_cidrs = ["192.0.2.1/32"]

  tags = local.tags
}

# Prod's server module, unchanged (spec 005 FR-009). The server joins internal only: uat has no
# database to reach (constitution IV).
module "server" {
  source   = "../../modules/server"
  for_each = var.servers

  env                 = "uat"
  role                = each.key
  compartment_id      = local.compartment_id
  availability_domain = local.availability_domains[var.availability_domain_offset % length(local.availability_domains)]
  ocpus               = each.value.ocpus
  memory_gb           = each.value.memory_gb
  boot_gb             = each.value.boot_gb
  subnet_id           = module.network.subnet_ids[each.value.subnet]
  nsg_ids             = [module.network.nsg_ids["internal"]]
  ssh_public_keys     = local.ssh_public_keys
  region              = var.region
  token_secret_id     = data.oci_vault_secrets.tunnel_token.secrets[0].id
  alarm_topic_id      = local.alert_topic_id
  tags                = local.tags
}
