# Private off-cloud backup stores on Cloudflare R2 (spec 008; constitution III, IV, VI). Prod and
# staging get separate stores (IV); none is public (III); prod's backups are locked until they
# expire, so a leaked key or a broken backup job cannot wipe them (VI; spec Clarifications Q2).
# The access keys are bootstrap's (spec 001 FR-018): each works only on objects in its own store
# and reaches pons through the prod vault. This module creates no key and no public access.
#
# R2 rule ages are in SECONDS (provider schema 5.30); inputs are days, multiplied here.

locals {
  day_seconds = 86400
  locked      = { for k, s in var.stores : k => s if s.lock_days != null }
}

resource "cloudflare_r2_bucket" "this" {
  for_each = var.stores

  account_id = var.account_id
  name       = each.value.name
  # Fixed: the free tier covers Standard only (research R1, R13). The location is a hint honoured
  # only when a bucket name is first created; Frankfurt servers write here.
  storage_class = "Standard"
  location      = var.location
}

# One rule over the whole bucket: delete every object expire_days after upload, and abandon
# uploads left unfinished (FR-003, FR-004). In prod the lock below takes precedence, so an object
# is deleted at the first lifecycle run after its lock is met (research R2, verify at day 31).
resource "cloudflare_r2_bucket_lifecycle" "this" {
  for_each = var.stores

  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.this[each.key].name

  rules = [{
    id         = "expire"
    enabled    = true
    conditions = { prefix = "" }
    delete_objects_transition = {
      condition = { type = "Age", max_age = each.value.expire_days * local.day_seconds }
    }
    abort_multipart_uploads_transition = {
      condition = { type = "Age", max_age = each.value.abort_upload_days * local.day_seconds }
    }
  }]
}

# Locked objects cannot be deleted or overwritten (HTTP 409 ObjectLockedByBucketPolicy) until
# lock_days after upload, by any key, the expiry rule included (FR-009; research R2). pons must
# therefore give every backup a unique name.
resource "cloudflare_r2_bucket_lock" "this" {
  for_each = local.locked

  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.this[each.key].name

  rules = [{
    id        = "retain"
    enabled   = true
    prefix    = ""
    condition = { type = "Age", max_age_seconds = each.value.lock_days * local.day_seconds }
  }]
}

# The public r2.dev URL is off by default; declaring it off makes a hand change show as drift
# (FR-002; research R1, verify that it can be created disabled).
resource "cloudflare_r2_managed_domain" "this" {
  for_each = var.stores

  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.this[each.key].name
  enabled     = false
}
