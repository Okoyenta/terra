# The lifecycle service may act on objects in the environment's compartment only, and nothing
# tenancy-wide (spec 007 FR-011, research R6 fallback: OCI refused the bucket-scoped form).

mock_provider "oci" {}

variables {
  env              = "prod"
  tenancy_ocid     = "ocid1.tenancy.oc1..mock"
  region           = "eu-frankfurt-1"
  compartment_path = "ai:prod"
  tags             = { env = "prod", stack = "bootstrap" }
}

run "one_compartment_scoped_statement" {
  command = plan

  assert {
    condition = oci_identity_policy.this.statements == tolist([
      "Allow service objectstorage-eu-frankfurt-1 to manage object-family in compartment ai:prod",
    ])
    error_message = "The lifecycle service may manage the object family in ai:prod only."
  }

  assert {
    condition = alltrue([
      for st in oci_identity_policy.this.statements :
      strcontains(st, " in compartment ai:prod") && !strcontains(st, "tenancy") && !strcontains(st, "all-resources")
    ])
    error_message = "No tenancy-wide or all-resources right."
  }

  assert {
    condition     = oci_identity_policy.this.name == "prod-objectstorage-lifecycle-policy" && oci_identity_policy.this.freeform_tags["managed_by"] == "terra"
    error_message = "The policy is named prod-objectstorage-lifecycle-policy and tagged managed_by = terra."
  }
}

run "rejects_other_compartment" {
  command = plan

  variables {
    compartment_path = "ai"
  }

  expect_failures = [var.compartment_path]
}

run "rejects_bad_region" {
  command = plan

  variables {
    region = "frankfurt"
  }

  expect_failures = [var.region]
}
