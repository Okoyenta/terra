# The storage alarm, created with the buckets (constitution X; spec 007 FR-016, research R7). The
# free allowance is 20 GiB across the tenancy, so one alarm sums every bucket in the compartment,
# kept previous versions included, instead of one alarm per bucket. StoredBytes is emitted hourly per
# bucket, so the window is one hour; an empty bucket emits nothing, which is correct.
#
# verify after data exists: compare the query's value with the summed `approximateSize` of the
# buckets. If the sum is doubled or misses versions, use the fallback
# `StoredBytes[1h].groupBy(resourceID).max()` with the same threshold and note it in the runbook.

resource "oci_monitoring_alarm" "storage" {
  compartment_id        = var.compartment_id
  metric_compartment_id = var.compartment_id
  display_name          = "${var.env}-media-storage"
  namespace             = "oci_objectstorage"
  query                 = "StoredBytes[1h].grouping().sum() > ${format("%d", var.storage_alarm_gb * 1024 * 1024 * 1024)}"
  severity              = "WARNING"
  pending_duration      = "PT5M"
  is_enabled            = true
  destinations          = [var.alarm_topic_id]
  message_format        = "ONS_OPTIMIZED"
  body                  = "WARNING: ${var.env} media stores hold over ${var.storage_alarm_gb} GiB of the free 20 GiB (kept versions included). Runbook: docs/runbook.md#media-storage"

  repeat_notification_duration = "PT24H"

  freeform_tags = local.tags
}
