# The DB-system policy grants only Oracle's documented NSG and VNIC permissions, only to MySQL DB
# systems in the environment's compartment, only in that compartment (spec 006).

mock_provider "oci" {}

variables {
  env              = "prod"
  tenancy_ocid     = "ocid1.tenancy.oc1..mock"
  compartment_id   = "ocid1.compartment.oc1..mockprod"
  compartment_path = "ai:prod"
  tags             = { env = "prod", stack = "bootstrap" }
}

run "only_db_systems_in_prod_only_nsg_and_vnic" {
  command = plan

  assert {
    condition = oci_identity_policy.this.statements == tolist([
      "Allow any-user to {NETWORK_SECURITY_GROUP_UPDATE_MEMBERS} in compartment ai:prod where all {request.principal.type = 'mysqldbsystem', request.resource.compartment.id = 'ocid1.compartment.oc1..mockprod'}",
      "Allow any-user to {VNIC_CREATE, VNIC_UPDATE, VNIC_ASSOCIATE_NETWORK_SECURITY_GROUP, VNIC_DISASSOCIATE_NETWORK_SECURITY_GROUP} in compartment ai:prod where all {request.principal.type = 'mysqldbsystem', request.resource.compartment.id = 'ocid1.compartment.oc1..mockprod'}",
    ])
    error_message = "The policy must grant DB systems in ai:prod only the documented NSG-member and VNIC permissions, in ai:prod only."
  }

  assert {
    condition     = oci_identity_policy.this.name == "prod-mysql-dbsystems-policy" && oci_identity_policy.this.freeform_tags["managed_by"] == "terra"
    error_message = "The policy is named prod-mysql-dbsystems-policy and tagged managed_by = terra."
  }
}

run "rejects_other_compartment_path" {
  command = plan

  variables {
    compartment_path = "ai"
  }

  expect_failures = [var.compartment_path]
}
