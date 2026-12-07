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

# Each rule above is its own resource, so Terraform never sees a rule added by hand. Read every
# group's live rules and fail the plan (and so the drift check) unless they are exactly the rules in
# code (spec 003 US6; found by the T046 drift proof). Listing rules needs the plan credential's
# NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES permission (bootstrap).
# tflint-ignore: terraform_unused_declarations # read only for its postcondition
data "oci_core_network_security_group_security_rules" "live" {
  for_each = oci_core_network_security_group.this

  network_security_group_id = each.value.id

  # Read after the rules exist, so a first apply compares against the finished set.
  depends_on = [oci_core_network_security_group_security_rule.this]

  lifecycle {
    postcondition {
      condition = (
        toset([for r in self.security_rules : r.id]) ==
        toset([for k, r in oci_core_network_security_group_security_rule.this : r.id if local.nsg_rules[k].nsg == each.key])
      )
      error_message = "NSG ${each.value.display_name} has rules that are not in code (added or changed by hand). Remove them in OCI, or add them to modules/network; see docs/runbook.md#drift."
    }
  }
}
