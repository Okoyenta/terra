# One Arm server with no public address (spec 004; constitution II, III, VII, VIII). Its first boot
# reads the server's tunnel token from its environment's vault with the instance identity, then
# installs and starts cloudflared; nothing secret is in the boot data. Used unchanged by prod, uat
# and dev. Alarms are in alarms.tf, so a server never exists unwatched (constitution X).

locals {
  name = "${var.env}-${var.role}"
  tags = merge(var.tags, { role = var.role, managed_by = "terra" })
}

# Newest Ubuntu 24.04 aarch64 platform image for the A1 shape (research R3); never a fixed OCID.
data "oci_core_images" "ubuntu_arm" {
  compartment_id           = var.compartment_id
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = "VM.Standard.A1.Flex"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"

  # The Minimal variant has a different name; only the full image ships Oracle Cloud Agent.
  filter {
    name   = "display_name"
    values = ["^Canonical-Ubuntu-24\\.04-aarch64-.*"]
    regex  = true
  }

  lifecycle {
    postcondition {
      condition     = length(self.images) > 0
      error_message = "No Canonical Ubuntu 24.04 aarch64 image found for VM.Standard.A1.Flex in this region."
    }
  }
}

resource "oci_core_instance" "this" {
  availability_domain = var.availability_domain
  compartment_id      = var.compartment_id
  display_name        = local.name
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = var.ocpus
    memory_in_gbs = var.memory_gb
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu_arm.images[0].id
    boot_volume_size_in_gbs = var.boot_gb
  }

  create_vnic_details {
    subnet_id              = var.subnet_id
    nsg_ids                = var.nsg_ids
    assign_public_ip       = "false"
    skip_source_dest_check = false
  }

  # IMDS v1 off (constitution III).
  instance_options {
    are_legacy_imds_endpoints_disabled = true
  }

  # The CPU and memory alarms read the agent's metrics (research R10).
  agent_config {
    is_monitoring_disabled = false

    plugins_config {
      name          = "Compute Instance Monitoring"
      desired_state = "ENABLED"
    }
  }

  is_pv_encryption_in_transit_enabled = true

  metadata = {
    ssh_authorized_keys = join("\n", var.ssh_public_keys)
    # Only the secret's OCID and the region: never a credential (data-model.md Boot data).
    user_data = base64encode(templatefile("${path.module}/cloud-init.sh.tftpl", {
      region          = var.region
      token_secret_id = var.token_secret_id
    }))
  }

  freeform_tags = local.tags

  lifecycle {
    # A new image or key list never replaces or reboots a running server (FR-007); after first
    # boot keys belong to pons (research R9). The availability domain may differ from the input
    # after a capacity retry (research R7).
    # TEMPORARY: metadata["user_data"] is not ignored for one apply, so the servers whose first
    # boot failed (venv under noexec /run) are replaced and boot with the fixed script. A
    # follow-up PR puts it back; then a boot-script change never replaces a server again.
    ignore_changes = [
      source_details[0].source_id,
      metadata["ssh_authorized_keys"],
      availability_domain,
    ]
  }
}
