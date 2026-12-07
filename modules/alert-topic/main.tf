locals {
  tags = merge(var.tags, { managed_by = "terra" })
}

resource "oci_ons_notification_topic" "this" {
  compartment_id = var.compartment_id
  name           = var.name
  description    = "Alarm notifications from terra (${var.tags["stack"]})."

  freeform_tags = local.tags
}

resource "oci_ons_subscription" "email" {
  compartment_id = var.compartment_id
  topic_id       = oci_ons_notification_topic.this.id
  protocol       = "EMAIL"
  endpoint       = var.email

  freeform_tags = local.tags
}
