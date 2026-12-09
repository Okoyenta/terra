# App file storage (spec 007): two private buckets reached through the S3-compatible API, one for
# each app environment on the prod servers. Staging cannot touch prod files: each bucket has its own
# key, confined to it by bootstrap (spec 001 FR-015), delivered to pons through the prod vault as
# pons-media-prod-s3 / pons-media-staging-s3. The bucket names below must equal the names in
# bootstrap/identities.tf (storage_secrets); stacks/prod/tests run "media" checks them.
#
# Needs bootstrap's prod-objectstorage-lifecycle-policy (modules/storage-service-identity): without
# it OCI refuses the buckets' lifecycle policies.

module "media" {
  source = "../../modules/storage"

  env            = "prod"
  compartment_id = local.compartment_id
  region         = var.region

  buckets = {
    prod    = { name = "ai-media-prod", serves = "prod", versioning = true, previous_version_days = 30 }
    staging = { name = "ai-media-staging", serves = "staging", versioning = false }
  }

  alarm_topic_id   = module.alerts.topic_id
  storage_alarm_gb = 15

  tags = local.tags
}
