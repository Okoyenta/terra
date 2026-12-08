output "monitor_ids" {
  description = "Hostname => Better Stack monitor id."
  value       = { for h, m in betteruptime_monitor.this : h => m.id }
}

output "paused" {
  description = "Hostname => whether its monitor is paused."
  value       = { for h, m in betteruptime_monitor.this : h => m.paused }
}
