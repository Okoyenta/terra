# Private object storage buckets for app files, reached through the S3-compatible API so app code
# stays portable (spec 007; constitution IX). Every bucket is private (III); prod and staging get
# separate buckets (IV); the prod media bucket keeps previous versions (VI). The identities and their
# S3 keys are bootstrap's (spec 001 FR-015): each key works only on its own bucket and reaches pons
# through the prod vault. This module creates no identity, key or share link.

locals {
  tags = merge(var.tags, { role = "media", managed_by = "terra" })
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.compartment_id
}

resource "oci_objectstorage_bucket" "this" {
  for_each = var.buckets

  compartment_id = var.compartment_id
  namespace      = data.oci_objectstorage_namespace.this.namespace
  name           = each.value.name

  # Fixed (FR-002, FR-003): private; Standard tier, because Infrequent Access has retrieval and
  # minimum-retention fees (research R2); no events or replication; Oracle-managed encryption.
  access_type           = "NoPublicAccess"
  storage_tier          = "Standard"
  auto_tiering          = "Disabled"
  object_events_enabled = false

  # "Disabled" is the value for a bucket never versioned; turning versioning off later would be
  # "Suspended", which the input cannot express (research R3).
  versioning = each.value.versioning ? "Enabled" : "Disabled"

  freeform_tags = merge(local.tags, { serves = each.value.serves })
}

# One lifecycle policy per bucket (research R5). Oracle runs it itself, a few times a day; it needs
# bootstrap's <env>-objectstorage-lifecycle-policy (modules/storage-service-identity, research R6),
# or the apply fails with an authorisation error.
resource "oci_objectstorage_object_lifecycle_policy" "this" {
  for_each = var.buckets

  namespace = data.oci_objectstorage_namespace.this.namespace
  bucket    = oci_objectstorage_bucket.this[each.key].name

  # Every bucket (FR-010a): Oracle's StoredBytes metric excludes the parts of uploads that are
  # neither committed nor aborted, so the alarm cannot see them; they still count against the free
  # allowance.
  rules {
    name        = "abort-unfinished-uploads"
    target      = "multipart-uploads"
    action      = "ABORT"
    time_amount = var.abort_multipart_days
    time_unit   = "DAYS"
    is_enabled  = true
  }

  # Versioned buckets with a cleanup period (FR-009): Oracle counts the days from when a version
  # stops being current. Current objects are never touched by this rule.
  dynamic "rules" {
    for_each = each.value.previous_version_days == null ? [] : [each.value.previous_version_days]

    content {
      name        = "delete-previous-versions"
      target      = "previous-object-versions"
      action      = "DELETE"
      time_amount = rules.value
      time_unit   = "DAYS"
      is_enabled  = true
    }
  }
}
