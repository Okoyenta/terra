locals {
  tags = merge(var.tags, { managed_by = "terra" })
  name = "${var.env}-servers"
}

resource "oci_identity_dynamic_group" "this" {
  compartment_id = var.tenancy_ocid
  name           = local.name
  description    = "Every instance in the ${var.env} compartment."
  matching_rule  = "ALL {instance.compartment.id = '${var.compartment_id}'}"

  freeform_tags = local.tags
}

# Servers read secrets only from their own environment's compartment, which holds that
# environment's vault (data-model.md Dynamic group.grant; research.md R5, V3 fallback).
resource "oci_identity_policy" "this" {
  compartment_id = var.tenancy_ocid
  name           = "${local.name}-policy"
  description    = "${var.env} servers read their own environment's secrets only."
  statements = [
    "Allow dynamic-group ${local.name} to read secret-bundles in compartment ${var.compartment_path}",
  ]

  freeform_tags = local.tags
}
