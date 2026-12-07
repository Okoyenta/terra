resource "oci_identity_compartment" "this" {
  compartment_id = var.parent_id
  name           = var.name
  description    = var.description

  # Deleting a compartment needs a reviewed code change that flips this first.
  enable_delete = false

  freeform_tags = merge(var.tags, { managed_by = "terra" })
}
