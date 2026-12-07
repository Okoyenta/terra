# The tenancy budget (spec 002 US1; constitution II): 20 USD a month, emailing the owner at 1 USD
# of any spend, at 50 % and 100 % of actual spend, and when the forecast reaches 100 %
# (data-model.md "Fixed set in global").
module "budget" {
  source = "../../modules/budget"

  tenancy_ocid = var.tenancy_ocid
  name         = "tenancy-monthly"
  amount_usd   = 20
  alert_email  = var.alert_email

  alerts = {
    any-spend = { type = "ACTUAL", threshold_type = "ABSOLUTE", threshold = 1, severity = "WARNING", runbook = "budget-any-spend" }
    half      = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 50, severity = "WARNING", runbook = "budget-half" }
    exceeded  = { type = "ACTUAL", threshold_type = "PERCENTAGE", threshold = 100, severity = "CRITICAL", runbook = "budget-exceeded" }
    forecast  = { type = "FORECAST", threshold_type = "PERCENTAGE", threshold = 100, severity = "WARNING", runbook = "budget-forecast" }
  }

  tags = local.tags
}
