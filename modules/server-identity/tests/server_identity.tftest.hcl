mock_provider "oci" {}

variables {
  env              = "uat"
  tenancy_ocid     = "ocid1.tenancy.oc1..mock"
  compartment_id   = "ocid1.compartment.oc1..mockuat"
  compartment_path = "ai:uat"
  tags             = { env = "uat", stack = "bootstrap" }
}

run "servers_read_only_their_own_secrets" {
  command = plan

  assert {
    condition     = oci_identity_dynamic_group.this.matching_rule == "ALL {instance.compartment.id = 'ocid1.compartment.oc1..mockuat'}"
    error_message = "Membership must be every instance in the env compartment (data-model.md Dynamic group.matching rule)."
  }

  assert {
    condition = (
      length(oci_identity_policy.this.statements) == 1 &&
      oci_identity_policy.this.statements[0] == "Allow dynamic-group uat-servers to read secret-bundles in compartment ai:uat where target.secret.name = 'server-*'"
    )
    error_message = "The only grant is reading the servers' own secrets (server-*, the tunnel tokens) in the own compartment (data-model.md Dynamic group.grant; spec 006 research R8, FR-015)."
  }
}

run "rejects_other_compartment_path" {
  command = plan

  variables {
    compartment_path = "ai"
  }

  expect_failures = [var.compartment_path]
}
