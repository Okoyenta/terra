# What Object Storage itself may do, as the regional service principal, so it can carry out the
# lifecycle rules on the media buckets (spec 007 FR-011, research R6). Oracle refuses to create an
# object lifecycle policy unless `objectstorage-<region>` may act on the bucket's objects. One
# statement per bucket, each confined to that bucket in the environment's compartment.
#
# verify at the first prod apply: OCI accepts the bucket-scoped form. Fallback (research R6):
# "Allow service objectstorage-<region> to manage object-family in compartment <path>".

locals {
  tags = merge(var.tags, { managed_by = "terra" })
}

resource "oci_identity_policy" "this" {
  compartment_id = var.tenancy_ocid
  name           = "${var.env}-objectstorage-lifecycle-policy"
  description    = "Object Storage carries out the lifecycle rules on ${var.env}'s media buckets (spec 007)."
  statements = [
    for b in var.bucket_names :
    "Allow service objectstorage-${var.region} to manage objects in compartment ${var.compartment_path} where target.bucket.name = '${b}'"
  ]

  freeform_tags = local.tags
}
