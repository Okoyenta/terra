# The permanent uat pieces (spec 005 clarification Q2, research R1). A uat run holds no Cloudflare
# credential, so everything about uat that must outlive a run is here, applied only from main:
# the uat tunnel with ssh-uat behind Access, the uat-ci service token for pons, and the uat-alerts
# topic. Both tokens are written to uat-vault, where the uat server and pons read them. Nothing here
# reads uat's state; the uat stack finds these by name.

locals {
  uat_tags = {
    env   = "uat"
    stack = "global"
  }

  uat_compartment_id = data.oci_identity_compartments.uat.compartments[0].id

  uat_vault = {
    compartment_id = local.uat_compartment_id
    vault_id       = data.oci_kms_vaults.uat.vaults[0].id
    key_id         = data.oci_kms_keys.uat_secrets.keys[0].id
  }

  uat_zone_name = "appliedintelligent.com"

  # The one route: SSH to the uat server, for the owner and pons (spec 005 FR-011).
  uat_routes = {
    "ssh-uat" = { service = "ssh://localhost:22", access = "people-and-ci" }
  }

  # Idle between runs by design, so no active down alert (spec 005 FR-013, research R11).
  uat_tunnel_alert_on_down = false
}

# Compartments, the uat vault and its key, created by bootstrap, found by name (no hard-coded OCID).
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
      condition     = length(coalesce(self.compartments, [])) == 1
      error_message = "Expected exactly one active ai/uat compartment (bootstrap)."
    }
  }
}

data "oci_kms_vaults" "uat" {
  compartment_id = local.uat_compartment_id

  filter {
    name   = "display_name"
    values = ["uat-vault"]
  }

  filter {
    name   = "state"
    values = ["ACTIVE"]
  }

  lifecycle {
    postcondition {
      condition     = length(coalesce(self.vaults, [])) == 1
      error_message = "Expected exactly one active uat-vault in ai/uat. If none is listed, this credential cannot read ai/uat vaults yet: apply bootstrap with spec 005 PR 1 first."
    }
  }
}

data "oci_kms_keys" "uat_secrets" {
  compartment_id      = local.uat_compartment_id
  management_endpoint = data.oci_kms_vaults.uat.vaults[0].management_endpoint

  filter {
    name   = "display_name"
    values = ["uat-secrets-key"]
  }

  lifecycle {
    postcondition {
      condition     = length(coalesce(self.keys, [])) == 1
      error_message = "Expected exactly one uat-secrets-key in uat-vault. If none is listed, this credential cannot read ai/uat keys yet: apply bootstrap with spec 005 PR 1 first."
    }
  }
}

# uat-people (owner's email) and uat-ci (a token that opens ssh-uat only); the token's credentials go
# to uat-vault as pons-access-ci, and its expiry is alerted.
module "uat_access" {
  source = "../../modules/access"

  env         = "uat"
  account_id  = var.cloudflare_account_id
  owner_email = var.alert_email
  vault       = local.uat_vault
  tags        = local.uat_tags
}

# The one uat tunnel. Idle between runs, so its down alert is off (spec 005 FR-013, R11).
module "uat_tunnel" {
  source = "../../modules/tunnel"

  env               = "uat"
  role              = "uat"
  account_id        = var.cloudflare_account_id
  zone_id           = module.dns[local.uat_zone_name].zone_id
  zone_name         = local.uat_zone_name
  routes            = local.uat_routes
  access_policy_ids = module.uat_access.policy_ids
  vault             = local.uat_vault
  alert_email       = var.alert_email
  alert_on_down     = local.uat_tunnel_alert_on_down
  tags              = local.uat_tags
}

# The low-priority channel for uat alarms; permanent, so its email subscription is confirmed once.
module "uat_alerts" {
  source = "../../modules/alert-topic"

  name           = "uat-alerts"
  compartment_id = local.uat_compartment_id
  email          = var.alert_email
  tags           = local.uat_tags
}
