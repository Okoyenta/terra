# Read by the calling stack and handed to pons (spec 004 FR-025). There is no public_ip: servers
# have none (constitution III).

output "id" {
  description = "OCID of the server."
  value       = oci_core_instance.this.id
}

output "private_ip" {
  description = "Private IP of the server's primary VNIC."
  value       = oci_core_instance.this.private_ip
}

output "name" {
  description = "Display name, <env>-<role>."
  value       = local.name
}

output "role" {
  description = "The server's role."
  value       = var.role
}

output "alarm_ids" {
  description = "Alarm OCIDs keyed down, cpu, memory."
  value       = { for k, a in oci_monitoring_alarm.this : k => a.id }
}

output "settings" {
  description = "What the server was planned with (sizes, placement, groups, tags), for review and stack tests. Nothing secret."
  value = {
    ocpus               = oci_core_instance.this.shape_config[0].ocpus
    memory_gb           = oci_core_instance.this.shape_config[0].memory_in_gbs
    boot_gb             = tonumber(oci_core_instance.this.source_details[0].boot_volume_size_in_gbs)
    subnet_id           = oci_core_instance.this.create_vnic_details[0].subnet_id
    nsg_ids             = oci_core_instance.this.create_vnic_details[0].nsg_ids
    assign_public_ip    = oci_core_instance.this.create_vnic_details[0].assign_public_ip
    legacy_imds_off     = oci_core_instance.this.instance_options[0].are_legacy_imds_endpoints_disabled
    availability_domain = oci_core_instance.this.availability_domain
    tags                = oci_core_instance.this.freeform_tags
  }
}

output "boot_data" {
  description = "The first-boot script (base64). Holds only the region and the token secret's OCID, never a credential (tests assert it)."
  value       = oci_core_instance.this.metadata["user_data"]
}
