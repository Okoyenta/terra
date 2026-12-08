# Per-environment server identities: servers read only their own environment's secrets (FR-016).
module "server_identity" {
  source   = "../modules/server-identity"
  for_each = local.envs

  # The policy names its compartment by path ("ai:prod"), which Terraform cannot see as a dependency.
  depends_on = [module.compartment_env]

  env              = each.key
  tenancy_ocid     = var.tenancy_ocid
  compartment_id   = module.compartment_env[each.key].id
  compartment_path = "ai:${each.key}"
  tags             = merge(local.tags, { env = each.key })
}

# What prod's MySQL DB system may do itself: join prod's network security groups and manage its own
# VNIC (spec 006). Only prod has a database (constitution IV).
module "mysql_identity" {
  source = "../modules/mysql-identity"

  # The policy names its compartment by path ("ai:prod"), which Terraform cannot see as a dependency.
  depends_on = [module.compartment_env]

  env              = "prod"
  tenancy_ocid     = var.tenancy_ocid
  compartment_id   = module.compartment_env["prod"].id
  compartment_path = "ai:prod"
  tags             = merge(local.tags, { env = "prod" })
}
