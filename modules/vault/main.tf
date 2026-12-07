locals {
  tags = merge(var.tags, { managed_by = "terra" })
}

# A virtual (DEFAULT) vault and a software-protected key are Always Free.
resource "oci_kms_vault" "this" {
  compartment_id = var.compartment_id
  display_name   = "${var.env}-vault"
  vault_type     = "DEFAULT"

  freeform_tags = local.tags
}

resource "oci_kms_key" "secrets" {
  compartment_id      = var.compartment_id
  display_name        = "${var.env}-secrets-key"
  management_endpoint = oci_kms_vault.this.management_endpoint
  protection_mode     = "SOFTWARE"

  key_shape {
    algorithm = "AES"
    length    = 32
  }

  freeform_tags = local.tags
}
