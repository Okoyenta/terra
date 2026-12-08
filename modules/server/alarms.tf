# Down, CPU and memory alarms for the server, created with it (constitution X; research R10). Each
# names its severity and its docs/runbook.md entry.

locals {
  metric_filter = "{resourceId = \"${oci_core_instance.this.id}\"}"

  alarms = {
    # No CPU sample for 5 minutes: the server is stopped, hung, or its agent is dead.
    down = {
      severity = "CRITICAL"
      query    = "CpuUtilization[1m]${local.metric_filter}.absent()"
      pending  = "PT5M"
      repeat   = "PT2H"
      summary  = "${local.name} is down: no metrics for 5 minutes"
    }
    cpu = {
      severity = "WARNING"
      query    = "CpuUtilization[1m]${local.metric_filter}.mean() > ${var.alarm_thresholds.cpu_percent}"
      pending  = "PT15M"
      repeat   = null
      summary  = "${local.name} CPU above ${var.alarm_thresholds.cpu_percent}% for 15 minutes"
    }
    memory = {
      severity = "WARNING"
      query    = "MemoryUtilization[1m]${local.metric_filter}.mean() > ${var.alarm_thresholds.memory_percent}"
      pending  = "PT15M"
      repeat   = null
      summary  = "${local.name} memory above ${var.alarm_thresholds.memory_percent}% for 15 minutes"
    }
  }
}

resource "oci_monitoring_alarm" "this" {
  for_each = local.alarms

  compartment_id        = var.compartment_id
  metric_compartment_id = var.compartment_id
  display_name          = "${local.name}-${each.key}"
  namespace             = "oci_computeagent"
  query                 = each.value.query
  severity              = each.value.severity
  pending_duration      = each.value.pending
  is_enabled            = true
  destinations          = [var.alarm_topic_id]
  message_format        = "ONS_OPTIMIZED"
  body                  = "${each.value.severity}: ${each.value.summary}. Runbook: docs/runbook.md#server-${each.key}"

  repeat_notification_duration = each.value.repeat

  freeform_tags = local.tags
}
