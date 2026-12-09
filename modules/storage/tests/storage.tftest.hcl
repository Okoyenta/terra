# storage module invariants on a plan with mocked providers (spec 007 FR-001 to FR-019;
# contracts/storage-module.md Guarantees). Public access is also caught by trivy TERRA-OCI-001.

mock_provider "oci" {
  override_during = plan

  mock_data "oci_objectstorage_namespace" {
    defaults = { namespace = "mockns" }
  }
}

variables {
  env            = "prod"
  compartment_id = "ocid1.compartment.oc1..mockprod"
  region         = "eu-frankfurt-1"
  buckets = {
    prod    = { name = "ai-media-prod", serves = "prod", versioning = true, previous_version_days = 30 }
    staging = { name = "ai-media-staging", serves = "staging", versioning = false }
  }
  alarm_topic_id = "ocid1.onstopic.oc1.eu-frankfurt-1.mock"
  tags           = { env = "prod", stack = "prod" }
}

# --- US1 and US3: the stores (data-model.md Media bucket) ---

run "buckets" {
  command = plan

  assert {
    condition = (
      oci_objectstorage_bucket.this["prod"].name == "ai-media-prod" &&
      oci_objectstorage_bucket.this["staging"].name == "ai-media-staging" &&
      alltrue([for b in oci_objectstorage_bucket.this : b.compartment_id == var.compartment_id && b.namespace == "mockns"])
    )
    error_message = "Two buckets with the input names, in the given compartment and the tenancy's namespace (FR-001)."
  }

  assert {
    condition     = alltrue([for b in oci_objectstorage_bucket.this : b.access_type == "NoPublicAccess"])
    error_message = "Every bucket must be private: access_type NoPublicAccess (FR-002)."
  }

  assert {
    condition = alltrue([
      for b in oci_objectstorage_bucket.this :
      b.storage_tier == "Standard" && b.auto_tiering == "Disabled" && b.object_events_enabled == false
    ])
    error_message = "Standard tier, auto-tiering off, no object events (FR-003)."
  }

  assert {
    condition     = output.bucket_names == { prod = "ai-media-prod", staging = "ai-media-staging" }
    error_message = "bucket_names maps each key to its bucket name (FR-004)."
  }

  assert {
    condition     = output.s3_endpoint == "https://mockns.compat.objectstorage.eu-frankfurt-1.oraclecloud.com" && output.namespace == "mockns"
    error_message = "s3_endpoint is the namespace's S3-compatible endpoint in the region (FR-004)."
  }
}

run "rejects_bad_bucket_name" {
  command = plan

  variables {
    buckets = { prod = { name = "media_prod", serves = "prod", versioning = true } }
  }

  expect_failures = [var.buckets]
}

run "rejects_duplicate_bucket_names" {
  command = plan

  variables {
    buckets = {
      a = { name = "ai-media-prod", serves = "prod", versioning = true }
      b = { name = "ai-media-prod", serves = "staging", versioning = false }
    }
  }

  expect_failures = [var.buckets]
}

run "rejects_unknown_serves" {
  command = plan

  variables {
    buckets = { prod = { name = "ai-media-prod", serves = "uat", versioning = true } }
  }

  expect_failures = [var.buckets]
}

run "rejects_no_buckets" {
  command = plan

  variables {
    buckets = {}
  }

  expect_failures = [var.buckets]
}

run "rejects_bad_region" {
  command = plan

  variables {
    region = "frankfurt"
  }

  expect_failures = [var.region]
}

# --- US4: version history and cleanup (data-model.md Cleanup rule, Unfinished-upload rule) ---

run "history" {
  command = plan

  assert {
    condition     = oci_objectstorage_bucket.this["prod"].versioning == "Enabled" && oci_objectstorage_bucket.this["staging"].versioning == "Disabled"
    error_message = "Prod keeps previous versions; staging keeps none (FR-008, FR-010)."
  }

  assert {
    condition     = toset(keys(oci_objectstorage_object_lifecycle_policy.this)) == toset(["prod", "staging"])
    error_message = "Every bucket has one lifecycle policy (FR-010a)."
  }

  assert {
    condition = (
      length(oci_objectstorage_object_lifecycle_policy.this["prod"].rules) == 2 &&
      length([
        for r in oci_objectstorage_object_lifecycle_policy.this["prod"].rules : r
        if r.name == "delete-previous-versions" && r.target == "previous-object-versions" && r.action == "DELETE" &&
        tonumber(r.time_amount) == 30 && r.time_unit == "DAYS" && r.is_enabled == true && length(r.object_name_filter) == 0
      ]) == 1
    )
    error_message = "Prod deletes previous versions 30 days after they stop being current, with no filter (FR-009)."
  }

  assert {
    condition = alltrue([
      for k, p in oci_objectstorage_object_lifecycle_policy.this :
      length([
        for r in p.rules : r
        if r.name == "abort-unfinished-uploads" && r.target == "multipart-uploads" && r.action == "ABORT" &&
        tonumber(r.time_amount) == 7 && r.time_unit == "DAYS" && r.is_enabled == true
      ]) == 1
    ])
    error_message = "Every bucket abandons uploads left unfinished for 7 days (FR-010a)."
  }

  assert {
    condition = (
      length(oci_objectstorage_object_lifecycle_policy.this["staging"].rules) == 1 &&
      oci_objectstorage_object_lifecycle_policy.this["staging"].bucket == "ai-media-staging" &&
      oci_objectstorage_object_lifecycle_policy.this["prod"].bucket == "ai-media-prod"
    )
    error_message = "Staging's only rule is the unfinished-upload rule (FR-010)."
  }
}

run "rejects_days_without_versioning" {
  command = plan

  variables {
    buckets = { staging = { name = "ai-media-staging", serves = "staging", versioning = false, previous_version_days = 30 } }
  }

  expect_failures = [var.buckets]
}

run "rejects_zero_days" {
  command = plan

  variables {
    buckets = { prod = { name = "ai-media-prod", serves = "prod", versioning = true, previous_version_days = 0 } }
  }

  expect_failures = [var.buckets]
}

run "rejects_too_many_days" {
  command = plan

  variables {
    buckets = { prod = { name = "ai-media-prod", serves = "prod", versioning = true, previous_version_days = 366 } }
  }

  expect_failures = [var.buckets]
}

run "rejects_fractional_days" {
  command = plan

  variables {
    buckets = { prod = { name = "ai-media-prod", serves = "prod", versioning = true, previous_version_days = 1.5 } }
  }

  expect_failures = [var.buckets]
}

run "rejects_zero_abort_days" {
  command = plan

  variables {
    abort_multipart_days = 0
  }

  expect_failures = [var.abort_multipart_days]
}

run "rejects_too_many_abort_days" {
  command = plan

  variables {
    abort_multipart_days = 31
  }

  expect_failures = [var.abort_multipart_days]
}

# --- US6: the storage alarm (data-model.md Storage alarm) ---

run "alarm" {
  command = plan

  assert {
    condition = (
      oci_monitoring_alarm.storage.display_name == "prod-media-storage" &&
      oci_monitoring_alarm.storage.namespace == "oci_objectstorage" &&
      oci_monitoring_alarm.storage.compartment_id == var.compartment_id &&
      oci_monitoring_alarm.storage.metric_compartment_id == var.compartment_id
    )
    error_message = "One alarm on Object Storage metrics of the prod compartment (FR-016)."
  }

  assert {
    condition     = oci_monitoring_alarm.storage.query == "StoredBytes[1h].grouping().sum() > 16106127360"
    error_message = "The alarm sums every bucket's stored bytes and fires past 15 GiB (FR-016; research R7)."
  }

  assert {
    condition = (
      oci_monitoring_alarm.storage.severity == "WARNING" &&
      oci_monitoring_alarm.storage.pending_duration == "PT5M" &&
      oci_monitoring_alarm.storage.repeat_notification_duration == "PT24H" &&
      oci_monitoring_alarm.storage.is_enabled == true &&
      oci_monitoring_alarm.storage.destinations == tolist([var.alarm_topic_id])
    )
    error_message = "WARNING to the given topic, repeated daily (FR-016)."
  }

  assert {
    condition     = strcontains(oci_monitoring_alarm.storage.body, "docs/runbook.md#media-storage")
    error_message = "The alarm names its runbook entry (FR-017; constitution X)."
  }
}

run "rejects_alarm_at_free_limit" {
  command = plan

  variables {
    storage_alarm_gb = 20
  }

  expect_failures = [var.storage_alarm_gb]
}

run "rejects_zero_alarm" {
  command = plan

  variables {
    storage_alarm_gb = 0
  }

  expect_failures = [var.storage_alarm_gb]
}

# --- US7: tags (data-model.md Media bucket.freeform_tags) ---

run "tags" {
  command = plan

  assert {
    condition = alltrue([
      for t in concat([for b in oci_objectstorage_bucket.this : b.freeform_tags], [oci_monitoring_alarm.storage.freeform_tags]) :
      t["env"] == "prod" && t["stack"] == "prod" && t["role"] == "media" && t["managed_by"] == "terra"
    ])
    error_message = "Buckets and the alarm carry env, stack, role = media and managed_by = terra (FR-018)."
  }

  assert {
    condition = (
      oci_objectstorage_bucket.this["prod"].freeform_tags["serves"] == "prod" &&
      oci_objectstorage_bucket.this["staging"].freeform_tags["serves"] == "staging"
    )
    error_message = "Each bucket says which app environment it serves (FR-018)."
  }
}
