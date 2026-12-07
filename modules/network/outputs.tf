output "vcn_id" {
  description = "OCID of the network."
  value       = oci_core_vcn.this.id
}

output "vcn_cidr" {
  description = "IPv4 range of the network."
  value       = var.cidr
}

output "subnet_ids" {
  description = "Subnet OCIDs by subnet name."
  value       = { for k, s in oci_core_subnet.this : k => s.id }
}

output "nsg_ids" {
  description = "Network security group OCIDs by key: internal, db-client, mysql."
  value       = { for k, n in oci_core_network_security_group.this : k => n.id }
}

output "nat_gateway_id" {
  description = "OCID of the NAT gateway."
  value       = oci_core_nat_gateway.this.id
}

output "service_gateway_id" {
  description = "OCID of the service gateway."
  value       = oci_core_service_gateway.this.id
}

output "bastion_id" {
  description = "OCID of the break-glass bastion."
  value       = oci_bastion_bastion.this.id
}

output "bastion_client_cidrs" {
  description = "Addresses currently allowed to open a bastion session (the placeholder unless an incident is open)."
  value       = oci_bastion_bastion.this.client_cidr_block_allow_list
}
