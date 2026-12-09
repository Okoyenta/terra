# The lifecycle service may manage objects only in the named media buckets, in the environment's
# compartment only, and nothing else (spec 007 FR-011, research R6).

mock_provider "oci" {}

variables {
  env              = "prod"
  tenancy_ocid     = "ocid1.tenancy.oc1..mock"
  region           = "eu-frankfurt-1"
  compartment_path = "ai:prod"
  bucket_names     = ["ai-media-prod", "ai-media-staging"]
  tags             = { env = "prod", stack = "bootstrap" }
}

run "one_bucket_scoped_statement_per_bucket" {
  command = plan

  assert {
    condition = oci_identity_policy.this.statements == tolist([
      "Allow service objectstorage-eu-frankfurt-1 to manage objects in compartment ai:prod where target.bucket.name = 'ai-media-prod'",
      "Allow service objectstorage-eu-frankfurt-1 to manage objects in compartment ai:prod where target.bucket.name = 'ai-media-staging'",
    ])
    error_message = "The lifecycle service may manage objects only in each named bucket in ai:prod."
  }

  assert {
    condition = alltrue([
      for st in oci_identity_policy.this.statements :
      !strcontains(st, "object-family") && !strcontains(st, " buckets ") && !strcontains(st, "tenancy")
    ])
    error_message = "No family-wide, bucket-management or tenancy-wide right."
  }

  assert {
    condition     = oci_identity_policy.this.name == "prod-objectstorage-lifecycle-policy" && oci_identity_policy.this.freeform_tags["managed_by"] == "terra"
    error_message = "The policy is named prod-objectstorage-lifecycle-policy and tagged managed_by = terra."
  }
}

run "rejects_empty_bucket_list" {
  command = plan

  variables {
    bucket_names = []
  }

  expect_failures = [var.bucket_names]
}

run "rejects_bad_region" {
  command = plan

  variables {
    region = "frankfurt"
  }

  expect_failures = [var.region]
}
