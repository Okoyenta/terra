output "monitor_ids" {
  description = "Hostname => Better Stack monitor id."
  value       = { for h, m in betteruptime_monitor.this : h => m.id }
}

output "paused" {
  description = "Hostname => whether its monitor is paused."
  value       = { for h, m in betteruptime_monitor.this : h => m.paused }
}

output "checks" {
  description = "Hostname => what its monitor checks: url, monitor_type, required_keyword and name (spec 014; lets stacks test their settings)."
  value = {
    for h, m in betteruptime_monitor.this : h => {
      url              = m.url
      monitor_type     = m.monitor_type
      required_keyword = m.required_keyword
      name             = m.pronounceable_name
    }
  }
}
