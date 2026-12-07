# Break-glass access when Cloudflare is down (constitution III; spec 003 FR-011). Closed by
# default: the allow-list holds a documentation address. terra never creates a session
# (TERRA-OCI-007); sessions are opened by hand, last at most 3 hours, and are never drift.
# Bastion names allow letters and digits only, hence <env>bastion (research R5).
resource "oci_bastion_bastion" "this" {
  compartment_id               = var.compartment_id
  bastion_type                 = "STANDARD" # OCI stores it upper-case; "standard" forces replacement on every plan
  name                         = "${var.env}bastion"
  target_subnet_id             = oci_core_subnet.this[var.bastion_subnet_key].id
  client_cidr_block_allow_list = var.bastion_client_cidrs
  max_session_ttl_in_seconds   = 10800

  freeform_tags = local.tags
}
