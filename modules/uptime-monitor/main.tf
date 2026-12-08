# Outside uptime checks of public hostnames on Better Stack's free plan (spec 004 FR-018; constitution
# X). The provider token comes from BETTERUPTIME_API_TOKEN. Better Stack monitors have no severity or
# tags, so the name carries the severity, the runbook entry and the tag marker (plan.md gate 10).

resource "betteruptime_monitor" "this" {
  for_each = var.hostnames

  url                = "https://${each.key}/"
  monitor_type       = "status"
  check_frequency    = 180
  email              = true
  paused             = !var.enabled
  pronounceable_name = "${var.severity} ${var.runbook_entry} ${each.key} managed_by=terra env=${var.tags["env"]} stack=${var.tags["stack"]} role=${each.value}"
}
