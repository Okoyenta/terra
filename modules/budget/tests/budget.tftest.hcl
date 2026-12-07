# Budget invariants on a plan with a mocked provider (spec 002 FR-001–FR-003;
# data-model.md Budget.amount_usd, Budget.target, Budget.reset_period, Budget.alerts, Budget.tags;
# Alert.type, Alert.threshold_type, Alert.threshold, Alert.severity, Alert.runbook, Alert.recipients).

mock_provider "oci" {}

variables {
  tenancy_ocid = "ocid1.tenancy.oc1..mock"
  name         = "tenancy-monthly"
  amount_usd   = 20
  alert_email  = "owner@example.com"
  tags         = { env = "shared", stack = "global" }
  alerts = {
    any-spend = { type = "ACTUAL", threshold_type = "ABSOLUTE", threshold = 1, severity = "WARNING", runbook = "budget-any-spend" }
    half      = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 50, severity = "WARNING", runbook = "budget-half" }
    exceeded  = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 100, severity = "CRITICAL", runbook = "budget-exceeded" }
    forecast  = { type = "FORECAST", threshold_type = "PERCENTAGE", threshold = 100, severity = "WARNING", runbook = "budget-forecast" }
  }
}

run "one_monthly_budget_over_the_tenancy" {
  command = plan

  assert {
    condition     = oci_budget_budget.this.compartment_id == var.tenancy_ocid && oci_budget_budget.this.targets == tolist([var.tenancy_ocid]) && oci_budget_budget.this.target_type == "COMPARTMENT"
    error_message = "The budget must live in and target the whole tenancy."
  }

  assert {
    condition     = oci_budget_budget.this.reset_period == "MONTHLY" && oci_budget_budget.this.amount == 20
    error_message = "The budget must be a monthly 20 USD budget."
  }

  assert {
    condition     = oci_budget_budget.this.freeform_tags["managed_by"] == "terra" && oci_budget_budget.this.freeform_tags["stack"] == "global"
    error_message = "The budget must carry the terra tags."
  }
}

run "one_rule_per_alert_with_severity_and_runbook" {
  command = plan

  assert {
    condition     = length(oci_budget_alert_rule.this) == 4
    error_message = "Exactly one alert rule per alert."
  }

  assert {
    condition = alltrue([for k, a in var.alerts : (
      oci_budget_alert_rule.this[k].type == a.type &&
      oci_budget_alert_rule.this[k].threshold_type == a.threshold_type &&
      oci_budget_alert_rule.this[k].threshold == a.threshold
    )])
    error_message = "Each rule must carry its alert's type, threshold type and threshold."
  }

  assert {
    condition = alltrue([for k, a in var.alerts : (
      strcontains(oci_budget_alert_rule.this[k].message, "[${a.severity}]") &&
      strcontains(oci_budget_alert_rule.this[k].message, "docs/runbook.md#${a.runbook}")
    )])
    error_message = "Each rule's message must name its severity and runbook entry (constitution X)."
  }

  assert {
    condition     = alltrue([for r in oci_budget_alert_rule.this : nonsensitive(r.recipients) == "owner@example.com"])
    error_message = "Every alert must email the owner's alert address."
  }
}

run "rejects_zero_amount" {
  command = plan

  variables {
    amount_usd = 0
  }

  expect_failures = [var.amount_usd]
}

run "rejects_three_alerts" {
  command = plan

  variables {
    alerts = {
      any-spend = { type = "ACTUAL", threshold_type = "ABSOLUTE", threshold = 1, severity = "WARNING", runbook = "budget-any-spend" }
      half      = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 50, severity = "WARNING", runbook = "budget-half" }
      exceeded  = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 100, severity = "CRITICAL", runbook = "budget-exceeded" }
    }
  }

  expect_failures = [var.alerts]
}

run "rejects_unknown_type" {
  command = plan

  variables {
    alerts = {
      any-spend = { type = "ACTUAL", threshold_type = "ABSOLUTE", threshold = 1, severity = "WARNING", runbook = "budget-any-spend" }
      half      = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 50, severity = "WARNING", runbook = "budget-half" }
      exceeded  = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 100, severity = "CRITICAL", runbook = "budget-exceeded" }
      forecast  = { type = "PREDICTED", threshold_type = "PERCENTAGE", threshold = 100, severity = "WARNING", runbook = "budget-forecast" }
    }
  }

  expect_failures = [var.alerts]
}

run "rejects_bad_email" {
  command = plan

  variables {
    alert_email = "not-an-email"
  }

  expect_failures = [var.alert_email]
}
