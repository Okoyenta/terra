# A private network with no way in from the internet (spec 003; constitution III, IV).
# No internet gateway, no public IP, no peering (trivy TERRA-OCI-002/003/005/006). Out through the
# NAT gateway; Oracle services through the service gateway. Used unchanged by prod, uat and dev.

locals {
  tags = merge(var.tags, { managed_by = "terra" })

  # NSG rules (data-model.md "Network security group"). One map so tests can inspect every rule.
  nsg_rules = {
    # Servers talk freely to each other (FR-007).
    internal-self = {
      nsg         = "internal"
      direction   = "INGRESS"
      protocol    = "all"
      source_type = "NETWORK_SECURITY_GROUP"
      source      = oci_core_network_security_group.this["internal"].id
      port        = null
    }
    # Break-glass SSH from the bastion's private endpoint only, never from the internet (FR-012).
    internal-ssh-bastion = {
      nsg         = "internal"
      direction   = "INGRESS"
      protocol    = "6"
      source_type = "CIDR_BLOCK"
      source      = "${oci_bastion_bastion.this.private_endpoint_ip_address}/32"
      port        = 22
    }
    # Out to the NAT and service gateways (FR-007). Egress is not limited by constitution III.
    internal-egress = {
      nsg         = "internal"
      direction   = "EGRESS"
      protocol    = "all"
      source_type = null
      source      = null
      port        = null
    }
    scratch-open-ssh = {
      nsg         = "internal"
      direction   = "INGRESS"
      protocol    = "6"
      source_type = "CIDR_BLOCK"
      source      = "0.0.0.0/0"
      port        = 22
    }
    # The database accepts connections only from db-client members (FR-008).
    mysql-from-db-client = {
      nsg         = "mysql"
      direction   = "INGRESS"
      protocol    = "6"
      source_type = "NETWORK_SECURITY_GROUP"
      source      = oci_core_network_security_group.this["db-client"].id
      port        = 3306
    }
  }
}

# The region's Oracle services, for the service gateway (no hard-coded OCID).
data "oci_core_services" "this" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

resource "oci_core_vcn" "this" {
  compartment_id = var.compartment_id
  cidr_blocks    = [var.cidr]
  display_name   = "${var.env}-vcn"
  dns_label      = var.env

  freeform_tags = local.tags
}

# The cloud creates a default security list that allows SSH from anywhere. It is taken over in
# the same apply and left with no rules at all (FR-006, research R2).
resource "oci_core_default_security_list" "this" {
  manage_default_resource_id = oci_core_vcn.this.default_security_list_id
  compartment_id             = var.compartment_id
  display_name               = "${var.env}-default-sl"

  freeform_tags = local.tags

  ingress_security_rules {
    protocol = "6"
    source   = "0.0.0.0/0"
  }
}

# Taken over so a hand-added route shows as drift; no subnet uses it (FR-006, research R3).
resource "oci_core_default_route_table" "this" {
  manage_default_resource_id = oci_core_vcn.this.default_route_table_id
  compartment_id             = var.compartment_id
  display_name               = "${var.env}-default-rt"

  freeform_tags = local.tags
}

# Taken over with the values the cloud already sets: the VCN resolver and its search domain.
resource "oci_core_default_dhcp_options" "this" {
  manage_default_resource_id = oci_core_vcn.this.default_dhcp_options_id
  compartment_id             = var.compartment_id
  display_name               = "${var.env}-default-dhcp"

  options {
    type        = "DomainNameServer"
    server_type = "VcnLocalPlusInternet"
  }

  options {
    type                = "SearchDomain"
    search_domain_names = ["${var.env}.oraclevcn.com"]
  }

  freeform_tags = local.tags
}

resource "oci_core_nat_gateway" "this" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.env}-nat"
  block_traffic  = false

  freeform_tags = local.tags
}

resource "oci_core_service_gateway" "this" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.env}-sgw"

  services {
    service_id = data.oci_core_services.this.services[0].id
  }

  freeform_tags = local.tags
}

# One table per subnet with exactly two routes: the internet through NAT, Oracle services through
# the service gateway (FR-004).
resource "oci_core_route_table" "this" {
  for_each = var.subnets

  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.env}-rt-${each.key}"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.this.id
    description       = "Internet, outbound only"
  }

  route_rules {
    destination       = data.oci_core_services.this.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.this.id
    description       = "Oracle services, privately"
  }

  freeform_tags = local.tags
}

resource "oci_core_subnet" "this" {
  for_each = var.subnets

  compartment_id             = var.compartment_id
  vcn_id                     = oci_core_vcn.this.id
  cidr_block                 = each.value.cidr
  display_name               = "${var.env}-${each.key}"
  dns_label                  = each.key
  prohibit_public_ip_on_vnic = true
  prohibit_internet_ingress  = true
  route_table_id             = oci_core_route_table.this[each.key].id
  security_list_ids          = [oci_core_default_security_list.this.id]

  freeform_tags = local.tags
}

# SCRATCH (T047, never merged): deliberate violations.
resource "oci_core_internet_gateway" "scratch" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
}

resource "oci_core_network_security_group_security_rule" "scratch" {
  network_security_group_id = oci_core_network_security_group.this["internal"].id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = "0.0.0.0/0"
}
