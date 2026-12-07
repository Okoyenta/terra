# Read by later briefs in this stack (server, database). Nothing reads prod across stacks
# (constitution IV); nothing here is secret.

output "vcn_id" {
  description = "OCID of the prod network."
  value       = module.network.vcn_id
}

output "vcn_cidr" {
  description = "IPv4 range of the prod network."
  value       = module.network.vcn_cidr
}

output "subnet_ids" {
  description = "Prod subnet OCIDs by name (app, data)."
  value       = module.network.subnet_ids
}

output "nsg_ids" {
  description = "Prod network security group OCIDs by key (internal, db-client, mysql)."
  value       = module.network.nsg_ids
}

output "nat_gateway_id" {
  description = "OCID of the prod NAT gateway."
  value       = module.network.nat_gateway_id
}

output "service_gateway_id" {
  description = "OCID of the prod service gateway."
  value       = module.network.service_gateway_id
}

output "bastion_id" {
  description = "OCID of the prod break-glass bastion."
  value       = module.network.bastion_id
}

output "bastion_client_cidrs" {
  description = "Addresses currently allowed to open a prod bastion session."
  value       = module.network.bastion_client_cidrs
}
