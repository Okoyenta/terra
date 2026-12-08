# Ids and the address only: the admin password never leaves the vault and the state (FR-013, FR-014).

output "id" {
  description = "OCID of the DB system."
  value       = oci_mysql_mysql_db_system.this.id
}

output "endpoint" {
  description = "Private address and port of the DB system, for pons (FR-003)."
  value = {
    host = oci_mysql_mysql_db_system.this.ip_address
    port = oci_mysql_mysql_db_system.this.port
  }
}

output "admin_secret_id" {
  description = "OCID of the vault secret pons-mysql-admin (the id, never the value)."
  value       = oci_vault_secret.admin.id
}

output "nsg_ids" {
  description = "NSGs the DB system is in: only the mysql NSG (FR-002). Lets the stack's tests prove the wiring."
  value       = oci_mysql_mysql_db_system.this.nsg_ids
}

output "alarm_ids" {
  description = "Alarm OCIDs by kind."
  value       = { storage = oci_monitoring_alarm.storage.id }
}
