# Server module invariants on a plan with a mocked provider (spec 004 FR-002, FR-004, FR-006,
# FR-007, FR-009, FR-016; contracts/modules.md `modules/server`). Static guarantees for every
# instance in the repo are the trivy check TERRA-OCI-008.

mock_provider "oci" {
  override_during = plan
}

override_data {
  target = data.oci_core_images.ubuntu_arm
  values = {
    images = [{ id = "ocid1.image.oc1.eu-frankfurt-1.mock-ubuntu-2404-aarch64", display_name = "Canonical-Ubuntu-24.04-aarch64-2026.11.01-0" }]
  }
}

# Computed ids are unknown in a plan; a fixed id lets the alarm queries be compared.
override_resource {
  target          = oci_core_instance.this
  override_during = plan
  values          = { id = "ocid1.instance.oc1.eu-frankfurt-1.mock-app" }
}

variables {
  env                 = "prod"
  role                = "app"
  compartment_id      = "ocid1.compartment.oc1..mock-prod"
  availability_domain = "Xyz1:EU-FRANKFURT-1-AD-1"
  ocpus               = 1
  memory_gb           = 6
  boot_gb             = 50
  subnet_id           = "ocid1.subnet.oc1.eu-frankfurt-1.mock-app"
  nsg_ids             = ["ocid1.networksecuritygroup.oc1.eu-frankfurt-1.mock-internal"]
  ssh_public_keys     = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockOwnerKeyMockOwnerKeyMockOwnerKey owner"]
  region              = "eu-frankfurt-1"
  token_secret_id     = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock-app-token"
  alarm_topic_id      = "ocid1.onstopic.oc1.eu-frankfurt-1.mock-prod-alerts"
  tags                = { env = "prod", stack = "prod" }
}

# --- US1: shape, image, sizes, names ------------------------------------------------------------

run "a1_ubuntu_with_the_given_size" {
  command = plan

  assert {
    condition     = oci_core_instance.this.shape == "VM.Standard.A1.Flex"
    error_message = "Every server uses the free Arm shape VM.Standard.A1.Flex (constitution II)."
  }

  assert {
    condition = (
      oci_core_instance.this.shape_config[0].ocpus == 1 &&
      oci_core_instance.this.shape_config[0].memory_in_gbs == 6 &&
      tonumber(oci_core_instance.this.source_details[0].boot_volume_size_in_gbs) == 50
    )
    error_message = "shape_config and the boot volume follow ocpus, memory_gb and boot_gb."
  }

  assert {
    condition     = oci_core_instance.this.source_details[0].source_id == "ocid1.image.oc1.eu-frankfurt-1.mock-ubuntu-2404-aarch64"
    error_message = "The image is the newest one the lookup returns, never a fixed OCID."
  }

  assert {
    condition = (
      data.oci_core_images.ubuntu_arm.operating_system == "Canonical Ubuntu" &&
      data.oci_core_images.ubuntu_arm.operating_system_version == "24.04" &&
      data.oci_core_images.ubuntu_arm.shape == "VM.Standard.A1.Flex" &&
      data.oci_core_images.ubuntu_arm.sort_by == "TIMECREATED" &&
      data.oci_core_images.ubuntu_arm.sort_order == "DESC"
    )
    error_message = "The image lookup is Ubuntu 24.04 for the A1 shape, newest first (research R3)."
  }

  assert {
    condition     = oci_core_instance.this.display_name == "prod-app"
    error_message = "Server display names are <env>-<role> (FR-024)."
  }

  assert {
    condition     = output.name == "prod-app" && output.role == "app"
    error_message = "name and role outputs follow env and role."
  }
}

run "rejects_fractional_ocpus" {
  command = plan
  variables {
    ocpus = 1.5
  }
  expect_failures = [var.ocpus]
}

run "rejects_zero_ocpus" {
  command = plan
  variables {
    ocpus = 0
  }
  expect_failures = [var.ocpus]
}

run "rejects_memory_below_one_gb_per_core" {
  command = plan
  variables {
    ocpus     = 2
    memory_gb = 1
  }
  expect_failures = [var.memory_gb]
}

run "rejects_memory_above_64_gb_per_core" {
  command = plan
  variables {
    memory_gb = 65
  }
  expect_failures = [var.memory_gb]
}

run "rejects_boot_below_47_gb" {
  command = plan
  variables {
    boot_gb = 49
  }
  expect_failures = [var.boot_gb]
}

run "rejects_boot_above_200_gb" {
  command = plan
  variables {
    boot_gb = 201
  }
  expect_failures = [var.boot_gb]
}

run "rejects_a_private_key_as_ssh_key" {
  command = plan
  variables {
    ssh_public_keys = ["-----BEGIN OPENSSH PRIVATE KEY----- mock"]
  }
  expect_failures = [var.ssh_public_keys]
}

# --- US2: no public address, legacy metadata off ------------------------------------------------

run "no_public_ip_and_no_legacy_metadata" {
  command = plan

  assert {
    condition     = oci_core_instance.this.create_vnic_details[0].assign_public_ip == "false"
    error_message = "No server may have a public IP (constitution III, FR-006)."
  }

  assert {
    condition     = oci_core_instance.this.instance_options[0].are_legacy_imds_endpoints_disabled == true
    error_message = "The legacy metadata endpoint (IMDS v1) must be disabled (constitution III, FR-006)."
  }

  assert {
    condition     = oci_core_instance.this.create_vnic_details[0].subnet_id == var.subnet_id && toset(oci_core_instance.this.create_vnic_details[0].nsg_ids) == toset(var.nsg_ids)
    error_message = "The VNIC is in the given subnet and security groups."
  }
}

# --- US3: boot data holds no credential and does one job ----------------------------------------

run "boot_data_holds_no_credential" {
  command = plan

  assert {
    condition = (
      strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), var.token_secret_id) &&
      strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), "eu-frankfurt-1")
    )
    error_message = "The boot script carries only the token secret's OCID and the region."
  }

  assert {
    condition = (
      !strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), "eyJ") &&
      !strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), "TUNNEL_TOKEN=ey")
    )
    error_message = "No tunnel token (base64 JSON, starting eyJ) may appear in boot data (constitution VII, FR-008)."
  }

  assert {
    condition = (
      length(regexall("apt-get \\$APT_WAIT install", base64decode(oci_core_instance.this.metadata["user_data"]))) == 2 &&
      length(regexall("apt-get install", base64decode(oci_core_instance.this.metadata["user_data"]))) == 0 &&
      toset(regexall("apt-get \\$APT_WAIT install -y --no-install-recommends ([a-z0-9.-]+)\n", base64decode(oci_core_instance.this.metadata["user_data"]))) ==
      toset([["python3-venv"], ["cloudflared"]])
    )
    error_message = "The boot step installs only python3-venv (to read the vault) and cloudflared (constitution VIII, FR-009), each waiting for the package lock."
  }

  # Regression (first prod boot): /run is mounted noexec on Ubuntu, so nothing may be built or run
  # from there; and Ubuntu's own first-boot updates may hold the package lock.
  assert {
    condition = (
      !strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), "/run/") &&
      strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), "mktemp -d /root/terra-boot.") &&
      strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), "APT_WAIT=\"-o DPkg::Lock::Timeout=900\"")
    )
    error_message = "The boot script builds its throwaway environment under /root (not noexec /run) and waits for the package lock."
  }

  # Regression (uat boot, 2026-12-08): a few seconds without name lookups right after launch stopped
  # the script before the tunnel. Every internet step is retried.
  assert {
    condition = alltrue([
      for step in [
        "retry boot_packages\n",
        "retry \"$BOOT_DIR/venv/bin/pip\" install",
        "retry curl -fsSL https://pkg.cloudflare.com/",
        "retry tunnel_packages\n",
      ] : strcontains(base64decode(oci_core_instance.this.metadata["user_data"]), step)
    ]) && length(regexall("(?m)^apt-get ", base64decode(oci_core_instance.this.metadata["user_data"]))) == 0
    error_message = "Every step that needs the internet (packages, pip, Cloudflare's key) is retried; no apt-get runs unretried."
  }

  assert {
    condition     = !can(regex("(?m)^\\s*set -[a-z]*x", base64decode(oci_core_instance.this.metadata["user_data"])))
    error_message = "The boot script must not trace commands (set -x), so the token never reaches the cloud-init log."
  }

  assert {
    condition     = strcontains(oci_core_instance.this.metadata["ssh_authorized_keys"], "ssh-ed25519 ")
    error_message = "The public SSH keys are given at first boot."
  }
}

# --- US6: three alarms with severity and runbook ------------------------------------------------

run "three_alarms_with_severity_and_runbook" {
  command = plan

  assert {
    condition     = toset(keys(oci_monitoring_alarm.this)) == toset(["down", "cpu", "memory"])
    error_message = "Each server has a down, a CPU and a memory alarm (constitution X, FR-016)."
  }

  assert {
    condition = (
      oci_monitoring_alarm.this["down"].severity == "CRITICAL" &&
      oci_monitoring_alarm.this["cpu"].severity == "WARNING" &&
      oci_monitoring_alarm.this["memory"].severity == "WARNING"
    )
    error_message = "down is CRITICAL; cpu and memory are WARNING (data-model.md Server alarms)."
  }

  assert {
    condition = alltrue([
      for k, a in oci_monitoring_alarm.this : strcontains(a.body, "docs/runbook.md#server-${k}") && strcontains(a.body, a.severity)
    ])
    error_message = "Each alarm body names its severity and its runbook entry (constitution X, FR-019)."
  }

  assert {
    condition = (
      oci_monitoring_alarm.this["down"].query == "CpuUtilization[1m]{resourceId = \"ocid1.instance.oc1.eu-frankfurt-1.mock-app\"}.absent()" &&
      oci_monitoring_alarm.this["down"].pending_duration == "PT5M" &&
      oci_monitoring_alarm.this["cpu"].query == "CpuUtilization[1m]{resourceId = \"ocid1.instance.oc1.eu-frankfurt-1.mock-app\"}.mean() > 80" &&
      oci_monitoring_alarm.this["cpu"].pending_duration == "PT15M" &&
      oci_monitoring_alarm.this["memory"].query == "MemoryUtilization[1m]{resourceId = \"ocid1.instance.oc1.eu-frankfurt-1.mock-app\"}.mean() > 90" &&
      oci_monitoring_alarm.this["memory"].pending_duration == "PT15M"
    )
    error_message = "Alarm queries and wait times follow research R10."
  }

  assert {
    condition = alltrue([
      for a in oci_monitoring_alarm.this : a.namespace == "oci_computeagent" && a.destinations == tolist([var.alarm_topic_id]) && a.is_enabled
    ])
    error_message = "Alarms read the agent metrics and send to the alert topic."
  }

  assert {
    condition     = oci_monitoring_alarm.this["down"].display_name == "prod-app-down"
    error_message = "Alarm names are <env>-<role>-<kind>."
  }
}

# --- FR-024: tags -------------------------------------------------------------------------------

run "tags_on_server_and_alarms" {
  command = plan

  assert {
    condition = (
      oci_core_instance.this.freeform_tags["env"] == "prod" &&
      oci_core_instance.this.freeform_tags["stack"] == "prod" &&
      oci_core_instance.this.freeform_tags["role"] == "app" &&
      oci_core_instance.this.freeform_tags["managed_by"] == "terra"
    )
    error_message = "Servers carry env, stack, role and managed_by = terra (constitution X, FR-024)."
  }

  assert {
    condition     = alltrue([for a in oci_monitoring_alarm.this : a.freeform_tags["managed_by"] == "terra" && a.freeform_tags["role"] == "app"])
    error_message = "Alarms carry the same tags."
  }
}

# --- US7: the availability domain comes from the input ------------------------------------------

run "availability_domain_is_an_input" {
  command = plan

  variables {
    availability_domain = "Xyz1:EU-FRANKFURT-1-AD-2"
  }

  assert {
    condition     = oci_core_instance.this.availability_domain == "Xyz1:EU-FRANKFURT-1-AD-2"
    error_message = "The availability domain is chosen by the caller (capacity retries, research R7)."
  }
}
