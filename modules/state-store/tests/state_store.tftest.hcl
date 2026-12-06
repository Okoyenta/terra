mock_provider "oci" {}

variables {
  name           = "terraform-state"
  compartment_id = "ocid1.compartment.oc1..mockterraform"
  namespace      = "mockns"
  alarm_topic_id = "ocid1.onstopic.oc1..mock"
  tags           = { env = "shared", stack = "bootstrap" }
}

run "store_is_private_versioned_and_alarmed" {
  command = plan

  assert {
    condition     = oci_objectstorage_bucket.this.access_type == "NoPublicAccess"
    error_message = "State stores must deny public access (data-model.md State store.access_type)."
  }

  assert {
    condition     = oci_objectstorage_bucket.this.versioning == "Enabled"
    error_message = "State stores must be versioned (data-model.md State store.versioning)."
  }

  assert {
    condition     = oci_monitoring_alarm.storage.severity == "WARNING"
    error_message = "The storage alarm must carry severity WARNING (data-model.md State store.alarm)."
  }

  assert {
    condition     = strcontains(oci_monitoring_alarm.storage.body, "docs/runbook.md#state-store-growth")
    error_message = "The alarm must name its runbook entry (constitution X)."
  }

  assert {
    condition     = oci_objectstorage_bucket.this.freeform_tags["managed_by"] == "terra"
    error_message = "Buckets must be tagged managed_by = terra."
  }
}

run "rejects_unknown_store_name" {
  command = plan

  variables {
    name = "my-state"
  }

  expect_failures = [var.name]
}
