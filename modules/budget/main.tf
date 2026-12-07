locals {
  tags = merge(var.tags, { managed_by = "terra" })
}

# One monthly budget over the whole tenancy (spec 002 FR-001). Constitution II: it must exist
# before any server and must never be removed, so destroying it is refused outright.
resource "oci_budget_budget" "this" {
  compartment_id = var.tenancy_ocid
  display_name   = var.name
  description    = "Tenancy-wide monthly budget; managed by terra (stack ${var.tags["stack"]})."
  amount         = var.amount_usd
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [var.tenancy_ocid]

  freeform_tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

# Budget alert rules email their recipients directly; there is no subscription to confirm.
resource "oci_budget_alert_rule" "this" {
  for_each = var.alerts

  budget_id      = oci_budget_budget.this.id
  display_name   = "${var.name}-${each.key}"
  type           = each.value.type
  threshold_type = each.value.threshold_type
  threshold      = each.value.threshold
  recipients     = var.alert_email
  message        = "[${each.value.severity}] ${var.name} ${each.key}: see docs/runbook.md#${each.value.runbook}"
  description    = "${each.value.type} spend at ${each.value.threshold}${each.value.threshold_type == "PERCENTAGE" ? "%" : " USD"} (severity ${each.value.severity})."

  freeform_tags = local.tags
}
