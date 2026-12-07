# The prod stack (spec 003). It only wires modules together; nothing reads this stack's state
# (constitution IV). Servers, tunnels and the database join in later briefs.
locals {
  tags = {
    env   = "prod"
    stack = "prod"
  }
}

# Compartments are found by name, never by a hard-coded OCID (research R8).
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

module "network" {
  source = "../../modules/network"

  env            = "prod"
  compartment_id = data.oci_identity_compartments.prod.compartments[0].id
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
