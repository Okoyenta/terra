# r2 module invariants on a plan with a mocked provider (spec 008 FR-001 to FR-009;
# contracts/r2-and-pages-modules.md modules/r2 Guarantees).

mock_provider "cloudflare" {
  override_during = plan
}

variables {
  account_id = "0123456789abcdef0123456789abcdef"
  stores = {
    prod    = { name = "ai-backups-prod", expire_days = 30, lock_days = 30 }
    staging = { name = "ai-backups-staging", expire_days = 7 }
  }
}

# --- US1: private Standard stores, expiry and abandoned uploads (guarantees 1-3) ---

run "stores_are_private_standard_buckets" {
  command = plan

  assert {
    condition = (
      cloudflare_r2_bucket.this["prod"].name == "ai-backups-prod" &&
      cloudflare_r2_bucket.this["staging"].name == "ai-backups-staging" &&
      alltrue([for b in cloudflare_r2_bucket.this : b.storage_class == "Standard" && b.location == "weur" && b.account_id == var.account_id])
    )
    error_message = "Two Standard-class buckets with the input names (FR-001; research R1: the free tier covers Standard only)."
  }

  assert {
    condition     = alltrue([for k in keys(var.stores) : cloudflare_r2_managed_domain.this[k].enabled == false && cloudflare_r2_managed_domain.this[k].bucket_name == var.stores[k].name])
    error_message = "Every store's public r2.dev URL is declared off (FR-002; research R1)."
  }
}

run "expiry_and_abandoned_uploads" {
  command = plan

  assert {
    condition = alltrue([
      for k, s in var.stores : length(cloudflare_r2_bucket_lifecycle.this[k].rules) == 1 && alltrue([
        for r in cloudflare_r2_bucket_lifecycle.this[k].rules :
        r.enabled && r.conditions.prefix == "" &&
        r.delete_objects_transition.condition.type == "Age" &&
        r.delete_objects_transition.condition.max_age == s.expire_days * 86400 &&
        r.abort_multipart_uploads_transition.condition.type == "Age" &&
        r.abort_multipart_uploads_transition.condition.max_age == 7 * 86400
      ])
    ])
    error_message = "Each store has one enabled rule over the whole bucket: delete at expire_days, abort unfinished uploads at 7 days, in seconds (FR-003, FR-004)."
  }

  assert {
    condition = (
      cloudflare_r2_bucket_lifecycle.this["prod"].rules[0].delete_objects_transition.condition.max_age == 2592000 &&
      cloudflare_r2_bucket_lifecycle.this["staging"].rules[0].delete_objects_transition.condition.max_age == 604800
    )
    error_message = "Prod expires at 30 days and staging at 7 (FR-003)."
  }
}

run "outputs_carry_names_and_endpoint_only" {
  command = plan

  assert {
    condition     = output.bucket_names == { prod = "ai-backups-prod", staging = "ai-backups-staging" }
    error_message = "bucket_names maps each key to its bucket."
  }

  assert {
    condition     = output.endpoint == "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com"
    error_message = "endpoint is the account's S3 endpoint."
  }

  assert {
    condition = (
      output.retention["prod"].expire_days == 30 && output.retention["prod"].lock_days == 30 &&
      output.retention["staging"].expire_days == 7 && output.retention["staging"].lock_days == null
    )
    error_message = "retention gives each store's expiry and lock days."
  }
}

# --- US2: prod is locked for its retention; staging is not (guarantee 4) ---

run "lock_on_prod_only" {
  command = plan

  assert {
    condition     = keys(cloudflare_r2_bucket_lock.this) == ["prod"]
    error_message = "Only the prod store has a lock (FR-009)."
  }

  assert {
    condition = (
      length(cloudflare_r2_bucket_lock.this["prod"].rules) == 1 &&
      cloudflare_r2_bucket_lock.this["prod"].rules[0].enabled &&
      cloudflare_r2_bucket_lock.this["prod"].rules[0].prefix == "" &&
      cloudflare_r2_bucket_lock.this["prod"].rules[0].condition.type == "Age" &&
      cloudflare_r2_bucket_lock.this["prod"].rules[0].condition.max_age_seconds == 2592000 &&
      cloudflare_r2_bucket_lock.this["prod"].bucket_name == "ai-backups-prod"
    )
    error_message = "The prod lock is one enabled Age rule over the whole bucket for 30 days (FR-009)."
  }
}

# --- Guarantee 5: validations ---

run "rejects_lock_longer_than_expiry" {
  command = plan

  variables {
    stores = { prod = { name = "ai-backups-prod", expire_days = 30, lock_days = 31 } }
  }

  expect_failures = [var.stores]
}

run "rejects_bad_name" {
  command = plan

  variables {
    stores = { prod = { name = "backups-prod", expire_days = 30 } }
  }

  expect_failures = [var.stores]
}

run "rejects_zero_days" {
  command = plan

  variables {
    stores = { staging = { name = "ai-backups-staging", expire_days = 0 } }
  }

  expect_failures = [var.stores]
}

run "rejects_abort_upload_days_31" {
  command = plan

  variables {
    stores = { staging = { name = "ai-backups-staging", expire_days = 7, abort_upload_days = 31 } }
  }

  expect_failures = [var.stores]
}

run "rejects_unknown_key" {
  command = plan

  variables {
    stores = { dev = { name = "ai-backups-prod", expire_days = 7 } }
  }

  expect_failures = [var.stores]
}

run "rejects_key_pointing_at_the_other_store" {
  command = plan

  variables {
    stores = { prod = { name = "ai-backups-staging", expire_days = 30 } }
  }

  expect_failures = [var.stores]
}
