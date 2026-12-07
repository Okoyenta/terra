output "name" {
  description = "Bucket name."
  value       = oci_objectstorage_bucket.this.name
}

output "id" {
  description = "Bucket id."
  value       = oci_objectstorage_bucket.this.bucket_id
}
