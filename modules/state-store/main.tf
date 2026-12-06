locals {
  tags = merge(var.tags, { managed_by = "terra" })
}

resource "oci_objectstorage_bucket" "this" {
  compartment_id = var.compartment_id
  namespace      = var.namespace
  name           = var.name

  # State contains secrets: never public, always versioned (constitution VI, VII).
  access_type           = "NoPublicAccess"
  versioning            = "Enabled"
  storage_tier          = "Standard"
  object_events_enabled = false

  freeform_tags = local.tags
}

resource "oci_monitoring_alarm" "storage" {
  compartment_id        = var.compartment_id
  metric_compartment_id = var.compartment_id
  display_name          = "${var.name}-storage"
  namespace             = "oci_objectstorage"
  query                 = "StoredBytes[1h]{resourceDisplayName = \"${var.name}\"}.max() > ${var.alarm_threshold_bytes}"
  severity              = "WARNING"
  pending_duration      = "PT1H"
  is_enabled            = true
  destinations          = [var.alarm_topic_id]
  message_format        = "ONS_OPTIMIZED"
  body                  = "State store ${var.name} holds more than ${var.alarm_threshold_bytes} bytes. Runbook: docs/runbook.md#state-store-growth"

  freeform_tags = local.tags
}
