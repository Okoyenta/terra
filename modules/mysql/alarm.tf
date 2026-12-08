# The storage alarm, created with the database (constitution X; spec 006 FR-017, research R9). The
# free system's 50 GB cannot grow, so the owner is warned early. It names its severity and its
# docs/runbook.md entry.
#
# verify at the first apply: the metric name. If oci_mysql_database has no DbVolumeUtilization, use
# the storage-percent metric `oci monitoring metric list --namespace oci_mysql_database` shows, with
# the same threshold (research R9).

resource "oci_monitoring_alarm" "storage" {
  compartment_id        = var.compartment_id
  metric_compartment_id = var.compartment_id
  display_name          = "${local.name}-storage"
  namespace             = "oci_mysql_database"
  query                 = "DbVolumeUtilization[5m]{resourceId = \"${oci_mysql_mysql_db_system.this.id}\"}.max() > ${var.storage_alarm_percent}"
  severity              = "WARNING"
  pending_duration      = "PT5M"
  is_enabled            = true
  destinations          = [var.alarm_topic_id]
  message_format        = "ONS_OPTIMIZED"
  body                  = "WARNING: ${local.name} storage over ${var.storage_alarm_percent}% of 50 GB. Runbook: docs/runbook.md#mysql-storage"

  repeat_notification_duration = "PT24H"

  freeform_tags = local.tags
}
