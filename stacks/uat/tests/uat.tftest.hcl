# uat stack values on a plan with mocked providers (spec 005 FR-008 to FR-010, FR-013, FR-016;
# data-model.md "uat run"). Each module's own invariants are tested in modules/*/tests; here the uat
# values, the isolation from prod and the wiring are checked. scripts/tests/uat-root.test.sh checks
# that the root holds no Cloudflare provider and no other stack's state.

mock_provider "oci" {
  override_during = plan

  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [
        { name = "Xyz1:EU-FRANKFURT-1-AD-1" },
        { name = "Xyz1:EU-FRANKFURT-1-AD-2" },
        { name = "Xyz1:EU-FRANKFURT-1-AD-3" },
      ]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [{ id = "ocid1.image.oc1.eu-frankfurt-1.mock-ubuntu", display_name = "Canonical-Ubuntu-24.04-aarch64-2026.11.01-0" }]
    }
  }
}

mock_provider "time" {
  override_during = plan

  mock_resource "time_static" {
    defaults = { rfc3339 = "2026-12-08T10:00:00Z" }
  }
}

variables {
  tenancy_ocid    = "ocid1.tenancy.oc1..mock"
  region          = "eu-frankfurt-1"
  run_branch      = "005-uat-environment"
  run_commit      = "5e68b1f0000000000000000000000000000abcde"
  ssh_public_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockOwnerKeyMockOwnerKeyMockOwnerKey owner"]
}

override_data {
  override_during = plan
  target          = data.oci_identity_compartments.ai
  values          = { compartments = [{ id = "ocid1.compartment.oc1..mock-ai", name = "ai" }] }
}

override_data {
  override_during = plan
  target          = data.oci_identity_compartments.uat
  values          = { compartments = [{ id = "ocid1.compartment.oc1..mock-uat", name = "uat" }] }
}

# Written by global's uat.tf (spec 005 research R1); found here by name.
override_data {
  override_during = plan
  target          = data.oci_vault_secrets.tunnel_token
  values          = { secrets = [{ id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.uat-tunnel-token", secret_name = "server-uat-tunnel-token" }] }
}

override_data {
  override_during = plan
  target          = data.oci_vault_secrets.access_ci
  values          = { secrets = [{ id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.uat-access-ci", secret_name = "pons-access-ci" }] }
}

override_data {
  override_during = plan
  target          = data.oci_ons_notification_topics.uat_alerts
  values          = { notification_topics = [{ topic_id = "ocid1.onstopic.oc1.eu-frankfurt-1.uat-alerts", name = "uat-alerts" }] }
}

override_data {
  override_during = plan
  target          = module.network.data.oci_core_services.this
  values = {
    services = [{
      id         = "ocid1.service.oc1.eu-frankfurt-1.mock"
      name       = "All FRA Services In Oracle Services Network"
      cidr_block = "all-fra-services-in-oracle-services-network"
    }]
  }
}

# Distinct group and subnet ids, so membership and placement can be told apart.
override_resource {
  override_during = plan
  target          = module.network.oci_core_network_security_group.this["internal"]
  values          = { id = "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.internal" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_network_security_group.this["db-client"]
  values          = { id = "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.db-client" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_network_security_group.this["mysql"]
  values          = { id = "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.mysql" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_subnet.this["uat"]
  values          = { id = "ocid1.subnet.oc1.eu-frankfurt-1.uat" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_nat_gateway.this
  values          = { id = "ocid1.natgateway.oc1.eu-frankfurt-1.uat" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_service_gateway.this
  values          = { id = "ocid1.servicegateway.oc1.eu-frankfurt-1.uat" }
}

# --- US1: prod's modules, uat's values (FR-008, FR-009) -----------------------------------------

run "uat_network_from_the_prod_module" {
  command = plan

  assert {
    condition     = module.network.vcn_cidr == "10.20.0.0/16"
    error_message = "uat's network is 10.20.0.0/16 (constitution, Technical Constraints; FR-008)."
  }

  assert {
    condition     = keys(module.network.subnet_ids) == ["uat"]
    error_message = "uat has exactly one private subnet, uat (FR-008)."
  }

  # Subnet privacy, the emptied default list and the absence of an internet gateway are the
  # network module's own invariants (modules/network/tests).
  assert {
    condition     = length(module.network.bastion_client_cidrs) == 1 && module.network.bastion_client_cidrs[0] == "192.0.2.1/32"
    error_message = "uat's bastion is closed, as prod's (constitution III)."
  }
}

run "uat_has_its_own_nat_gateway" {
  command = plan

  assert {
    condition     = module.network.nat_gateway_id == "ocid1.natgateway.oc1.eu-frankfurt-1.uat" && module.network.service_gateway_id == "ocid1.servicegateway.oc1.eu-frankfurt-1.uat"
    error_message = "uat's egress leaves through its own NAT gateway in ai/uat, never through prod (FR-008, research R4)."
  }
}

run "uat_server_from_the_prod_module" {
  command = plan

  assert {
    condition     = keys(module.server) == ["uat"] && module.server["uat"].name == "uat-uat"
    error_message = "One uat server, uat-uat (FR-009)."
  }

  assert {
    condition = (
      module.server["uat"].settings.ocpus == 1 &&
      module.server["uat"].settings.memory_gb == 6 &&
      module.server["uat"].settings.boot_gb == 50 &&
      module.server["uat"].settings.subnet_id == "ocid1.subnet.oc1.eu-frankfurt-1.uat"
    )
    error_message = "The uat server has 1 core, 6 GB, 50 GB, in the uat subnet (FR-009; data-model.md Servers list)."
  }
}

run "handover_outputs" {
  command = plan

  assert {
    condition = (
      output.ssh_hostname == "ssh-uat.appliedintelligent.com" &&
      output.access_secret_id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.uat-access-ci" &&
      output.branch == "005-uat-environment" &&
      output.commit == "5e68b1f0000000000000000000000000000abcde" &&
      output.compartment == { name = "ai/uat", id = "ocid1.compartment.oc1..mock-uat" } &&
      output.tags["env"] == "uat" && output.tags["managed_by"] == "terra"
    )
    error_message = "The handover lists the SSH hostname, the uat pons-access-ci id, branch, commit, compartment and tags (FR-004)."
  }
}

# --- US1: the servers list (data-model.md Servers list) -----------------------------------------

run "rejects_a_second_server" {
  command = plan

  variables {
    servers = {
      uat  = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "uat" }
      uat2 = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "uat" }
    }
  }

  expect_failures = [var.servers]
}

run "rejects_a_role_other_than_uat" {
  command = plan

  variables {
    servers = { app = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "uat" } }
  }

  expect_failures = [var.servers]
}

run "rejects_two_cores" {
  command = plan

  variables {
    servers = { uat = { ocpus = 2, memory_gb = 6, boot_gb = 50, subnet = "uat" } }
  }

  expect_failures = [var.servers]
}

run "rejects_twelve_gb" {
  command = plan

  variables {
    servers = { uat = { ocpus = 1, memory_gb = 12, boot_gb = 50, subnet = "uat" } }
  }

  expect_failures = [var.servers]
}

run "rejects_150_gb" {
  command = plan

  variables {
    servers = { uat = { ocpus = 1, memory_gb = 6, boot_gb = 150, subnet = "uat" } }
  }

  expect_failures = [var.servers]
}

run "rejects_a_disk_below_the_minimum" {
  command = plan

  variables {
    servers = { uat = { ocpus = 1, memory_gb = 6, boot_gb = 40, subnet = "uat" } }
  }

  expect_failures = [var.servers]
}

run "rejects_another_subnet" {
  command = plan

  variables {
    servers = { uat = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app" } }
  }

  expect_failures = [var.servers]
}

run "accepts_workers_sized_disk" {
  command = plan

  variables {
    servers = { uat = { ocpus = 1, memory_gb = 6, boot_gb = 100, subnet = "uat" } }
  }

  assert {
    condition     = module.server["uat"].settings.boot_gb == 100
    error_message = "A 100 GB disk (workers' size) is allowed, to test workers-like changes (research R5)."
  }
}

# --- US2: isolation (FR-007, FR-008; constitution IV) -------------------------------------------

run "never_prod_or_dev" {
  command = plan

  assert {
    condition     = !contains(["10.10.0.0/16", "10.30.0.0/16"], module.network.vcn_cidr)
    error_message = "uat never uses prod's or dev's range (constitution IV)."
  }

  assert {
    condition     = data.oci_identity_compartments.uat.name == "uat" && local.compartment_id == "ocid1.compartment.oc1..mock-uat"
    error_message = "Everything uat builds is in ai/uat (FR-006)."
  }

  assert {
    condition     = module.server["uat"].settings.nsg_ids == toset(["ocid1.networksecuritygroup.oc1.eu-frankfurt-1.internal"])
    error_message = "The uat server is in internal only, never db-client or mysql: uat has no database to reach (constitution IV)."
  }
}

# --- US3: no public address, no credential in boot data (FR-009, FR-010) ------------------------

run "no_public_address_and_no_secret_in_boot_data" {
  command = plan

  assert {
    condition     = module.server["uat"].settings.assign_public_ip == "false" && module.server["uat"].settings.legacy_imds_off == true
    error_message = "The uat server has no public address and legacy metadata off (constitution III)."
  }

  assert {
    condition = (
      strcontains(base64decode(module.server["uat"].boot_data), "ocid1.vaultsecret.oc1.eu-frankfurt-1.uat-tunnel-token") &&
      !strcontains(base64decode(module.server["uat"].boot_data), "eyJ")
    )
    error_message = "Boot data names the uat tunnel token's secret OCID and holds no token (FR-010; constitution VII)."
  }
}

# --- US4 and US6: tags and alarms (FR-013; constitution X) ---------------------------------------

run "tags_carry_created_at" {
  command = plan

  assert {
    condition = (
      module.server["uat"].settings.tags["created_at"] == "2026-12-08T10:00:00Z" &&
      module.server["uat"].settings.tags["env"] == "uat" &&
      module.server["uat"].settings.tags["stack"] == "uat" &&
      module.server["uat"].settings.tags["role"] == "uat" &&
      module.server["uat"].settings.tags["managed_by"] == "terra" &&
      local.tags["created_at"] == "2026-12-08T10:00:00Z" &&
      output.created_at == "2026-12-08T10:00:00Z"
    )
    error_message = "Every uat resource carries env, role, stack, managed_by and created_at (constitution X; research R6)."
  }
}

run "alarms_go_to_uat_alerts" {
  command = plan

  assert {
    condition     = length(module.server["uat"].alarm_ids) == 3
    error_message = "The uat server gets the same three alarms as a prod server (FR-013)."
  }

  # The alarms' severity and runbook entry are the server module's own invariants
  # (modules/server/tests); here the destination is checked.
  assert {
    condition     = output.alert_topic == { name = "uat-alerts", id = "ocid1.onstopic.oc1.eu-frankfurt-1.uat-alerts" }
    error_message = "uat alarms go to uat-alerts in ai/uat, never prod-alerts (FR-013, SC-008)."
  }
}
