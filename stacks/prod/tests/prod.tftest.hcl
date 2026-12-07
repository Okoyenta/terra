# Prod stack values on a plan with a mocked provider (spec 003 FR-003, FR-011, FR-018). The module's
# own invariants are tested in modules/network/tests.

mock_provider "oci" {
  override_during = plan
}

variables {
  tenancy_ocid = "ocid1.tenancy.oc1..mock"
  region       = "eu-frankfurt-1"
}

override_data {
  target = data.oci_identity_compartments.ai
  values = { compartments = [{ id = "ocid1.compartment.oc1..mock-ai", name = "ai" }] }
}

override_data {
  target = data.oci_identity_compartments.prod
  values = { compartments = [{ id = "ocid1.compartment.oc1..mock-prod", name = "prod" }] }
}

override_data {
  target = module.network.data.oci_core_services.this
  values = {
    services = [{
      id         = "ocid1.service.oc1.eu-frankfurt-1.mock"
      name       = "All FRA Services In Oracle Services Network"
      cidr_block = "all-fra-services-in-oracle-services-network"
    }]
  }
}

run "prod_ranges_and_names" {
  command = plan

  assert {
    condition     = module.network.vcn_cidr == "10.10.0.0/16"
    error_message = "Prod's network is 10.10.0.0/16 (constitution, Technical Constraints)."
  }

  assert {
    condition = (
      length(module.network.subnet_ids) == 2 &&
      contains(keys(module.network.subnet_ids), "app") &&
      contains(keys(module.network.subnet_ids), "data")
    )
    error_message = "Prod has exactly an app and a data subnet (FR-003)."
  }

  assert {
    condition     = toset(keys(module.network.nsg_ids)) == toset(["internal", "db-client", "mysql"])
    error_message = "Prod has the internal, db-client and mysql groups."
  }
}

run "prod_bastion_placeholder" {
  command = plan

  assert {
    condition     = module.network.bastion_client_cidrs == tolist(["192.0.2.1/32"])
    error_message = "Prod's bastion stays closed: only the documentation address 192.0.2.1/32 (FR-011)."
  }
}
