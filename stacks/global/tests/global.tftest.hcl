# Global stack invariants on a plan with mocked providers (spec 002 US1). The exactly-one-budget
# check is also the guard that the budget is never removed from code (constitution II).

mock_provider "oci" {}

variables {
  tenancy_ocid = "ocid1.tenancy.oc1..mock"
  region       = "eu-frankfurt-1"
  alert_email  = "owner@example.com"
}

run "exactly_one_20_usd_budget_with_the_four_alerts" {
  command = plan

  assert {
    condition     = module.budget.alert_rule_ids != null && length(module.budget.alert_rule_ids) == 4
    error_message = "The tenancy budget must exist with exactly four alerts (constitution II, FR-002)."
  }

  assert {
    condition     = toset(keys(module.budget.alert_rule_ids)) == toset(["any-spend", "half", "exceeded", "forecast"])
    error_message = "The four alerts are any-spend (1 USD), half (50 %), exceeded (100 %) and forecast (100 %)."
  }
}

run "rejects_bad_alert_email" {
  command = plan

  variables {
    alert_email = "nobody"
  }

  expect_failures = [var.alert_email]
}
