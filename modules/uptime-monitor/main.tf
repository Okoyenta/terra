# Outside uptime checks of public hostnames on Better Stack's free plan (spec 004 FR-018; constitution
# X). The provider token comes from BETTERUPTIME_API_TOKEN. Better Stack monitors have no severity or
# tags, so the name carries the severity, the runbook entry and the tag marker (plan.md gate 10).
#
# A hostname with no check settings gets the spec 004 check: a success status from https://<host>/.
# One with a keyword gets a keyword check of its own path, so it can fail when the service behind it
# is broken and not only when nothing answers (spec 014 research R3, R4). Each monitor is paused
# unless its own key in `enabled` is true (spec 014 FR-008).

resource "betteruptime_monitor" "this" {
  for_each = var.hostnames

  url                = "https://${each.key}${each.value.path}"
  monitor_type       = each.value.keyword == null ? "status" : "keyword"
  required_keyword   = each.value.keyword
  check_frequency    = 180
  email              = true
  paused             = !lookup(var.enabled, each.key, false)
  pronounceable_name = "${var.severity} ${each.value.runbook_entry} ${each.key} managed_by=terra env=${var.tags["env"]} stack=${var.tags["stack"]} role=${each.value.role}"
}
