# What a MySQL DB system itself may do, as a resource principal (spec 006; Oracle's mandatory
# policies for MySQL HeatWave, "mandatory-policies-permissions" and "resource-principals"). A DB
# system attached to a network security group joins that group and manages its own VNIC; without
# these rules CREATE_DBSYSTEM fails with "Authorization failed or requested resource not found"
# (first prod apply, 2026-12-08). Only DB systems in this environment's compartment, only in that
# compartment, and only these permissions: no family-wide verb, nothing on data.

locals {
  tags = merge(var.tags, { managed_by = "terra" })

  # Matches only DB systems that live in this environment's compartment.
  condition = "where all {request.principal.type = 'mysqldbsystem', request.resource.compartment.id = '${var.compartment_id}'}"
}

resource "oci_identity_policy" "this" {
  compartment_id = var.tenancy_ocid
  name           = "${var.env}-mysql-dbsystems-policy"
  description    = "${var.env} MySQL DB systems join ${var.env}'s network security groups and manage their own VNIC (spec 006)."
  statements = [
    "Allow any-user to {NETWORK_SECURITY_GROUP_UPDATE_MEMBERS} in compartment ${var.compartment_path} ${local.condition}",
    "Allow any-user to {VNIC_CREATE, VNIC_UPDATE, VNIC_ASSOCIATE_NETWORK_SECURITY_GROUP, VNIC_DISASSOCIATE_NETWORK_SECURITY_GROUP} in compartment ${var.compartment_path} ${local.condition}",
  ]

  freeform_tags = local.tags
}
