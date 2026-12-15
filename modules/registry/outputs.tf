output "host" {
  description = "Registry host for login, push and fetch."
  value       = "ocir.${var.region}.oci.oraclecloud.com"
}

output "namespace" {
  description = "Object storage namespace, the first part of every repository path."
  value       = data.oci_objectstorage_namespace.this.namespace
}

output "repositories" {
  description = "Full repository path per app: <namespace>/fabrica/<app>."
  value       = { for app, r in oci_artifacts_container_repository.this : app => "${data.oci_objectstorage_namespace.this.namespace}/${r.display_name}" }
}
