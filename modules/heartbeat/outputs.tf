# The heartbeat's address is deliberately not an output (spec 009 FR-009, research R2).

output "heartbeat_id" {
  description = "Better Stack heartbeat id."
  value       = betteruptime_heartbeat.this.id
}

output "paused" {
  description = "Whether the heartbeat is paused."
  value       = betteruptime_heartbeat.this.paused
}

output "secret_id" {
  description = "OCID of the vault secret holding the heartbeat's address; pons reads the value with its own credential."
  value       = oci_vault_secret.this.id
}
