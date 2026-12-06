mock_provider "oci" {}

variables {
  name           = "bootstrap-alerts"
  compartment_id = "ocid1.compartment.oc1..mockterraform"
  email          = "owner@example.com"
  tags           = { env = "shared", stack = "bootstrap" }
}

run "one_topic_one_email_subscription" {
  command = plan

  assert {
    condition     = oci_ons_subscription.email.protocol == "EMAIL"
    error_message = "Alarms go to the owner by email."
  }

  assert {
    condition     = oci_ons_notification_topic.this.name == "bootstrap-alerts"
    error_message = "Topic name must be passed through."
  }
}

run "rejects_invalid_email" {
  command = plan

  variables {
    email = "not-an-email"
  }

  expect_failures = [var.email]
}
