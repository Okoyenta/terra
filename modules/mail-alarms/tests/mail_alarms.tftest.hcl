# Alarms on alert mail (spec 012 US5; research R7; data-model.md Alarm) on a mocked plan.

mock_provider "oci" {
  override_during = plan
}

variables {
  env            = "prod"
  compartment_id = "ocid1.compartment.oc1..mock-prod"
  alarm_topic_id = "ocid1.onstopic.oc1.eu-frankfurt-1.mock"
  tags           = { env = "prod", stack = "prod" }
}

run "the_six_alarms" {
  command = plan

  assert {
    condition = { for k, a in oci_monitoring_alarm.this : a.display_name => "${a.severity} ${a.query}" } == {
      "prod-alert-mail-volume"       = "WARNING EmailsAccepted[1d].grouping().sum() >= 80"
      "prod-alert-mail-hard-bounced" = "CRITICAL EmailsHardBounced[1h].grouping().sum() > 0"
      "prod-alert-mail-soft-bounced" = "CRITICAL EmailsSoftBounced[1h].grouping().sum() > 0"
      "prod-alert-mail-suppressed"   = "CRITICAL EmailsSuppressed[1h].grouping().sum() > 0"
      "prod-alert-mail-blocked"      = "CRITICAL EmailsBlocklist[1h].grouping().sum() > 0"
      "prod-alert-mail-complaint"    = "CRITICAL EmailComplaints[1h].grouping().sum() > 0"
    }
    error_message = "One WARNING for volume at 80 in a day and five CRITICAL ones for mail that does not arrive (research R7)."
  }

  assert {
    condition = alltrue([
      for k, a in oci_monitoring_alarm.this :
      a.namespace == "oci_emaildelivery" &&
      a.is_enabled &&
      a.compartment_id == "ocid1.compartment.oc1..mock-prod" &&
      a.metric_compartment_id == "ocid1.compartment.oc1..mock-prod" &&
      tolist(a.destinations) == tolist(["ocid1.onstopic.oc1.eu-frankfurt-1.mock"])
    ])
    error_message = "Every alarm watches the mail service and goes to the given topic, not through the mail service (FR-012)."
  }

  assert {
    condition = alltrue([
      for k, a in oci_monitoring_alarm.this :
      startswith(a.body, "${a.severity}: ") &&
      endswith(a.body, k == "volume" ? "docs/runbook.md#alert-mail-volume" : "docs/runbook.md#alert-mail-undelivered")
    ])
    error_message = "Every message starts with its severity and ends with its runbook entry (constitution X, FR-012)."
  }

  assert {
    condition = alltrue([
      for k, a in oci_monitoring_alarm.this :
      a.freeform_tags["env"] == "prod" && a.freeform_tags["stack"] == "prod" &&
      a.freeform_tags["role"] == "alert-mail" && a.freeform_tags["managed_by"] == "terra"
    ])
    error_message = "Every alarm carries the standard tags (constitution X)."
  }
}

run "rejects_a_limit_that_could_pass_the_free_allowance" {
  command = plan

  variables {
    volume_limit = 97
  }

  expect_failures = [var.volume_limit]
}

run "rejects_a_zero_limit" {
  command = plan

  variables {
    volume_limit = 0
  }

  expect_failures = [var.volume_limit]
}

run "rejects_a_fractional_limit" {
  command = plan

  variables {
    volume_limit = 10.5
  }

  expect_failures = [var.volume_limit]
}
