output "zone_id" {
  description = "The zone id."
  value       = cloudflare_zone.this.id
}

output "name_servers" {
  description = "Name servers Cloudflare assigned to the zone."
  value       = cloudflare_zone.this.name_servers
}

output "record_ids" {
  description = "Map of record key to record id."
  value       = { for k, r in cloudflare_dns_record.this : k => r.id }

  precondition {
    condition     = length(local.unmanaged_keys) == 0
    error_message = "Unmanaged records in ${var.zone_name} (adopt them in code or list them in unmanaged_record_exceptions; see docs/runbook.md#unmanaged-dns): ${join(", ", local.unmanaged_keys)}"
  }

  precondition {
    condition     = length(local.live_keys) < var.max_live_records
    error_message = "${var.zone_name} has at least max_live_records (${var.max_live_records}) records; raise max_live_records so the guard sees them all."
  }
}
