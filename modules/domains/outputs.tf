output "domain_names" {
  description = "Sorted list of managed domain names."
  value       = sort(keys(var.domains))

  precondition {
    condition     = length(local.unmanaged_zones) == 0
    error_message = "Zones in the account that are not in code (adopt them; see docs/runbook.md#unmanaged-dns): ${join(", ", local.unmanaged_zones)}"
  }
}

output "verified_registrations" {
  description = "Domains whose registration settings were read and matched code (empty when all are exceptions)."
  value       = sort(keys(data.http.registration))
}
