# bootstrap: compartments, vaults, state stores and alerting. Identities are in identities.tf,
# server identities in server-identities.tf, Cloudflare tokens in cloudflare.tf.
# This root only wires modules (constitution V).

locals {
  envs = toset(["prod", "uat", "dev"])

  tags = {
    env   = "shared"
    stack = "bootstrap"
  }

  state_stores = {
    stacks    = "terraform-state"
    bootstrap = "terraform-state-bootstrap"
    uat       = "terraform-state-uat"
  }

  s3_endpoint = "https://${data.oci_objectstorage_namespace.this.namespace}.compat.objectstorage.${var.region}.oraclecloud.com"
  # Oracle Container Registry in the home region (spec 015 research R1).
  registry_host = "ocir.${var.region}.oci.oraclecloud.com"
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# --- Compartments (data-model.md Compartment) --------------------------------------------------

module "compartment_ai" {
  source = "../modules/compartment"

  name        = "ai"
  parent_id   = var.tenancy_ocid
  description = "Applied Intelligent: parent of every environment compartment."
  tags        = local.tags
}

module "compartment_env" {
  source   = "../modules/compartment"
  for_each = local.envs

  name        = each.key
  parent_id   = module.compartment_ai.id
  description = "The ${each.key} environment."
  tags        = merge(local.tags, { env = each.key })
}

# Sibling of ai, so no right over the ai tree ever reaches a state store (research.md R4).
module "compartment_terraform" {
  source = "../modules/compartment"

  name        = "terraform"
  parent_id   = var.tenancy_ocid
  description = "Terraform state stores and bootstrap alerting; reachable only by per-bucket rules."
  tags        = local.tags
}

# --- Vaults (data-model.md Vault) ----------------------------------------------------------------

module "vault" {
  source   = "../modules/vault"
  for_each = local.envs

  env            = each.key
  compartment_id = module.compartment_env[each.key].id
  tags           = merge(local.tags, { env = each.key })
}

# --- Alerting and state stores (data-model.md State store) ----------------------------------------

module "alerts" {
  source = "../modules/alert-topic"

  name           = "bootstrap-alerts"
  compartment_id = module.compartment_terraform.id
  email          = var.alert_email
  tags           = local.tags
}

module "state_store" {
  source   = "../modules/state-store"
  for_each = local.state_stores

  name           = each.value
  compartment_id = module.compartment_terraform.id
  namespace      = data.oci_objectstorage_namespace.this.namespace
  alarm_topic_id = module.alerts.topic_id
  tags           = local.tags
}
