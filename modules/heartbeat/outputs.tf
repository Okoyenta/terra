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

# Settings read back by the stacks' tests (spec 013 FR-014); none carries the address.
output "name" {
  description = "The heartbeat's name: severity, runbook entry, what it watches and the tag marker."
  value       = betteruptime_heartbeat.this.name
}

output "period_seconds" {
  description = "How often a signal is expected, in seconds."
  value       = betteruptime_heartbeat.this.period
}

output "alert_after_seconds" {
  description = "Seconds of silence after the last signal before the owner is alerted (period plus grace)."
  value       = betteruptime_heartbeat.this.period + betteruptime_heartbeat.this.grace
}
