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

# Servers read only their own secrets, the tunnel tokens named server-<role>-tunnel-token, and only
# in their own environment's compartment (data-model.md Dynamic group.grant; research.md R5, V3
# fallback). The name condition keeps them from the other secrets the vault holds (the MySQL admin
# password, media and backup keys), which pons reads instead (spec 006 research R8, FR-015). A new
# server in the servers map needs no change here: its token name matches server-*.
resource "oci_identity_policy" "this" {
  compartment_id = var.tenancy_ocid
  name           = "${local.name}-policy"
  description    = "${var.env} servers read their own server-* secrets (tunnel tokens) in their own environment only."
  statements = [
    "Allow dynamic-group ${local.name} to read secret-bundles in compartment ${var.compartment_path} where target.secret.name = 'server-*'",
  ]

  freeform_tags = local.tags
}
