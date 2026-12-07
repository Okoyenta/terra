# Per-workload security groups (data-model.md "Network security group"; research R4). Membership
# is set by the server and database briefs: every server in internal, app and workers in
# db-client, the database in mysql.

resource "oci_core_network_security_group" "this" {
  for_each = toset(["internal", "db-client", "mysql"])

  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.env}-nsg-${each.key}"

  freeform_tags = local.tags
}

resource "oci_core_network_security_group_security_rule" "this" {
  for_each = local.nsg_rules

  network_security_group_id = oci_core_network_security_group.this[each.value.nsg].id
  direction                 = each.value.direction
  protocol                  = each.value.protocol
  stateless                 = false
  description               = each.key

  source_type      = each.value.direction == "INGRESS" ? each.value.source_type : null
  source           = each.value.direction == "INGRESS" ? each.value.source : null
  destination_type = each.value.direction == "EGRESS" ? "CIDR_BLOCK" : null
  destination      = each.value.direction == "EGRESS" ? "0.0.0.0/0" : null

  dynamic "tcp_options" {
    for_each = each.value.port == null ? [] : [each.value.port]
    content {
      destination_port_range {
        min = tcp_options.value
        max = tcp_options.value
      }
    }
  }
}
