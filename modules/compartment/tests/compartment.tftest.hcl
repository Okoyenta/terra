# Plan-only test with a mocked provider: never touches a real tenancy (FR-003).
mock_provider "oci" {}

variables {
  name        = "prod"
  parent_id   = "ocid1.compartment.oc1..mockparent"
  description = "Production environment"
  tags        = { env = "prod", stack = "bootstrap" }
}

run "compartment_is_delete_protected_and_tagged" {
  command = plan

  assert {
    condition     = oci_identity_compartment.this.enable_delete == false
    error_message = "Compartments must not be deletable by Terraform (data-model.md Compartment.enable_delete)."
  }

  assert {
    condition     = oci_identity_compartment.this.freeform_tags["managed_by"] == "terra"
    error_message = "Every resource must carry managed_by = terra (constitution X)."
  }

  assert {
    condition     = oci_identity_compartment.this.freeform_tags["stack"] == "bootstrap"
    error_message = "Caller tags must be passed through."
  }

  assert {
    condition     = oci_identity_compartment.this.compartment_id == var.parent_id
    error_message = "The compartment must be created under the given parent."
  }
}

run "rejects_invalid_name" {
  command = plan

  variables {
    name = "Prod Env"
  }

  expect_failures = [var.name]
}

run "rejects_missing_stack_tag" {
  command = plan

  variables {
    tags = { env = "prod" }
  }

  expect_failures = [var.tags]
}
