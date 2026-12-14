# Alarms on OCI Email Delivery for alert mail (spec 012 US5). Alerts that stop arriving look the same as
# nothing being wrong, so these go to a notification topic and never by the mail service itself.
#
# One alarm per metric: a joined query may stay silent when one of its metrics was never sent
# (research R7). A metric exists only once mail has been sent, so a new alarm rests at OK.
#
# verify after the first mail (research V5, V6): that OCI accepts the 1d interval (fallback 24h, then
# `[1h].grouping().sum() >= 5`), that the sum equals the mail sent, and that suppressions are reported
# in this compartment.

locals {
  tags = merge(var.tags, { role = "alert-mail", managed_by = "terra" })

  undelivered = {
    hard-bounced = { metric = "EmailsHardBounced", what = "an alert email bounced: the owner's provider refused it for good, and Oracle now blocks the address" }
    soft-bounced = { metric = "EmailsSoftBounced", what = "an alert email was given up after repeated tries to deliver it" }
    suppressed   = { metric = "EmailsSuppressed", what = "an alert email was dropped because the address is on Oracle's suppression list" }
    blocked      = { metric = "EmailsBlocklist", what = "an alert email was stopped by a blocklist" }
    complaint    = { metric = "EmailComplaints", what = "an alert email was marked as spam, and Oracle now blocks the address" }
  }

  alarms = merge(
    {
      volume = {
        query    = "EmailsAccepted[1d].grouping().sum() >= ${var.volume_limit}"
        severity = "WARNING"
        body     = "WARNING: ${var.env} sent ${var.volume_limit} or more alert emails in 24 hours; 3,000 a month are free. Runbook: docs/runbook.md#alert-mail-volume"
      }
    },
    {
      for k, u in local.undelivered : k => {
        query    = "${u.metric}[1h].grouping().sum() > 0"
        severity = "CRITICAL"
        body     = "CRITICAL: ${var.env} ${u.what}. Alerts may not be reaching you. Runbook: docs/runbook.md#alert-mail-undelivered"
      }
    },
  )
}

resource "oci_monitoring_alarm" "this" {
  for_each = local.alarms

  compartment_id        = var.compartment_id
  metric_compartment_id = var.compartment_id
  display_name          = "${var.env}-alert-mail-${each.key}"
  namespace             = "oci_emaildelivery"
  query                 = each.value.query
  severity              = each.value.severity
  pending_duration      = "PT1M"
  is_enabled            = true
  destinations          = [var.alarm_topic_id]
  message_format        = "ONS_OPTIMIZED"
  body                  = each.value.body

  repeat_notification_duration = "PT24H"

  freeform_tags = local.tags
}
