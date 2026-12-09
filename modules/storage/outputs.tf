# Names and addresses only: the S3 keys are bootstrap's and reach pons through the vault, never
# through an output (spec 007 FR-004, FR-014).

output "bucket_names" {
  description = "Bucket name per key, for example { prod = \"ai-media-prod\", staging = \"ai-media-staging\" }."
  value       = { for k, b in oci_objectstorage_bucket.this : k => b.name }
}

output "namespace" {
  description = "The tenancy's Object Storage namespace."
  value       = data.oci_objectstorage_namespace.this.namespace
}

output "s3_endpoint" {
  description = "S3-compatible endpoint; clients use path-style addressing and the region id as signing region."
  value       = "https://${data.oci_objectstorage_namespace.this.namespace}.compat.objectstorage.${var.region}.oraclecloud.com"
}

output "alarm_id" {
  description = "OCID of the storage alarm."
  value       = oci_monitoring_alarm.storage.id
}

output "settings" {
  description = "What each bucket keeps and removes, and the alarm query; read by the stack tests and the proofs, never secret."
  value = {
    buckets = {
      for k, b in oci_objectstorage_bucket.this : k => {
        name        = b.name
        access_type = b.access_type
        versioning  = b.versioning
        rules = sort([
          for r in oci_objectstorage_object_lifecycle_policy.this[k].rules :
          "${r.target} ${r.action} ${r.time_amount} ${r.time_unit}"
        ])
      }
    }
    alarm_query        = oci_monitoring_alarm.storage.query
    alarm_destinations = oci_monitoring_alarm.storage.destinations
  }
}
