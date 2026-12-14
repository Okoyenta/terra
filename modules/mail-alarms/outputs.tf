output "alarm_ids" {
  description = "Alarm OCIDs by key (volume, hard-bounced, soft-bounced, suppressed, blocked, complaint)."
  value       = { for k, a in oci_monitoring_alarm.this : k => a.id }
}

output "destinations" {
  description = "Topics each alarm goes to, by key; read by the stack tests."
  value       = { for k, a in oci_monitoring_alarm.this : k => a.destinations }
}
