# What Object Storage itself may do, as the regional service principal, so it can carry out the
# object lifecycle rules on the environment's buckets (spec 007 FR-011, research R6). Oracle refuses
# to create a lifecycle policy unless `objectstorage-<region>` may act on the bucket's objects.
#
# Oracle's documented form, confined to the environment's compartment. The first prod apply showed
# that a statement scoped to each bucket by name is not enough: OCI refused both lifecycle policies
# with 400-InsufficientServicePermissions (run 48320159736, 2026-12-09), so this is research R6's
# fallback. In ai:prod the only buckets are the media buckets; the state stores live in the
# `terraform` compartment, out of reach.

locals {
  tags = merge(var.tags, { managed_by = "terra" })
}

resource "oci_identity_policy" "this" {
  compartment_id = var.tenancy_ocid
  name           = "${var.env}-objectstorage-lifecycle-policy"
  description    = "Object Storage carries out the lifecycle rules on ${var.env}'s buckets (spec 007)."
  statements = [
    "Allow service objectstorage-${var.region} to manage object-family in compartment ${var.compartment_path}",
  ]

  freeform_tags = local.tags
}
