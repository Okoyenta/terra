# Dev stack values on a plan with mocked providers (spec 010 FR-001 to FR-008, FR-015, FR-016,
# FR-018, FR-019; data-model.md). Each module's own invariants are tested in modules/*/tests; here
# the dev values, the isolation from prod and the wiring are checked. scripts/tests/dev-root.test.sh
# checks what a mocked plan cannot see: no `state` on the instance, the tunnel's down alert off, no
# peering, and global's as the only state read.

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

  mock_data "oci_kms_vaults" {
    defaults = {
      vaults = [{
        id                  = "ocid1.vault.oc1.eu-frankfurt-1.mock-dev"
        display_name        = "dev-vault"
        management_endpoint = "https://mock-management.kms.eu-frankfurt-1.oraclecloud.com"
      }]
    }
  }

  mock_data "oci_kms_keys" {
    defaults = {
      keys = [{ id = "ocid1.key.oc1.eu-frankfurt-1.mock-dev-secrets", display_name = "dev-secrets-key" }]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [{ id = "ocid1.image.oc1.eu-frankfurt-1.mock-ubuntu", display_name = "Canonical-Ubuntu-24.04-aarch64-2026.11.01-0" }]
    }
  }

  mock_data "oci_objectstorage_namespace" {
    defaults = { namespace = "mockns" }
  }

  mock_resource "oci_ons_notification_topic" {
    defaults = { id = "ocid1.onstopic.oc1.eu-frankfurt-1.dev-alerts" }
  }
}

mock_provider "cloudflare" {
  override_during = plan

  mock_resource "cloudflare_zero_trust_access_service_token" {
    defaults = { client_secret = "mock-client-secret-value", client_id = "mock-client-id.access" }
  }

  mock_resource "cloudflare_notification_policy" {
    defaults = { id = "notification-policy-mock" }
  }
}

mock_provider "random" {
  override_during = plan

  mock_resource "random_bytes" {
    defaults = { base64 = "bW9jay10dW5uZWwtc2VjcmV0LW1vY2stdHVubmVsLXNlY3JldA==" }
  }
}

variables {
  tenancy_ocid          = "ocid1.tenancy.oc1..mock"
  region                = "eu-frankfurt-1"
  cloudflare_account_id = "0123456789abcdef0123456789abcdef"
  alert_email           = "owner@example.com"
  ssh_public_keys       = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockOwnerKeyMockOwnerKeyMockOwnerKey owner"]
}

override_data {
  override_during = plan
  target          = data.oci_identity_compartments.ai
  values          = { compartments = [{ id = "ocid1.compartment.oc1..mock-ai", name = "ai" }] }
}

override_data {
  override_during = plan
  target          = data.oci_identity_compartments.dev
  values          = { compartments = [{ id = "ocid1.compartment.oc1..mock-dev", name = "dev" }] }
}

override_data {
  override_during = plan
  target          = data.terraform_remote_state.global
  values          = { outputs = { zone_ids = { "appliedintelligent.com" = "03ae8100378edd2e7c4174de49984350" } } }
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

# Distinct group, subnet and secret ids, so membership, placement and storage can be told apart.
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
  target          = module.network.oci_core_subnet.this["dev"]
  values          = { id = "ocid1.subnet.oc1.eu-frankfurt-1.dev" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_nat_gateway.this
  values          = { id = "ocid1.natgateway.oc1.eu-frankfurt-1.dev" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_service_gateway.this
  values          = { id = "ocid1.servicegateway.oc1.eu-frankfurt-1.dev" }
}

override_resource {
  override_during = plan
  target          = module.tunnel["dev"].oci_vault_secret.token
  values          = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.dev-tunnel-token" }
}

override_resource {
  override_during = plan
  target          = module.access.oci_vault_secret.ci
  values          = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.dev-access-ci" }
}

# --- US1: one server, its tunnel and Access (FR-002, FR-005, FR-006) ----------------------------

run "dev_server_from_the_prod_module" {
  command = plan

  assert {
    condition     = keys(module.server) == ["dev"] && module.server["dev"].name == "dev-dev"
    error_message = "One dev server, dev-dev (FR-002)."
  }

  assert {
    condition = (
      module.server["dev"].settings.ocpus == 1 &&
      module.server["dev"].settings.memory_gb == 6 &&
      module.server["dev"].settings.boot_gb == 50 &&
      module.server["dev"].settings.subnet_id == "ocid1.subnet.oc1.eu-frankfurt-1.dev"
    )
    error_message = "The dev server has 1 core, 6 GB, 50 GB, in the dev subnet (FR-002; data-model.md Servers list)."
  }
}

run "routes_and_access" {
  command = plan

  assert {
    condition = (
      module.tunnel["dev"].routes["ssh-dev"].hostname == "ssh-dev.appliedintelligent.com" &&
      module.tunnel["dev"].routes["ssh-dev"].service == "ssh://localhost:22" &&
      module.tunnel["dev"].routes["ssh-dev"].access == "people-and-ci"
    )
    error_message = "ssh-dev reaches the server's SSH port for the owner and pons's dev-ci token (FR-005, FR-006)."
  }

  assert {
    condition = (
      module.tunnel["dev"].routes["code"].hostname == "code.appliedintelligent.com" &&
      module.tunnel["dev"].routes["code"].service == var.servers["dev"].routes["code"].service &&
      module.tunnel["dev"].routes["code"].access == "people"
    )
    error_message = "code reaches the coding interface's local port for the owner only, never a CI token (FR-005, FR-006)."
  }

  assert {
    condition = (
      module.tunnel["dev"].routes["vscode"].hostname == "vscode.appliedintelligent.com" &&
      module.tunnel["dev"].routes["vscode"].service == "http://localhost:8080" &&
      module.tunnel["dev"].routes["vscode"].access == "people"
    )
    error_message = "vscode reaches code-server's local port 8080 for the owner only, never a CI token (FR-005, FR-006; docs/pons/dev-role.md)."
  }

  assert {
    condition     = toset(keys(module.tunnel["dev"].access_app_ids)) == toset(["ssh-dev", "code", "vscode"])
    error_message = "All three dev hostnames are behind Access; nothing in dev is public (FR-006)."
  }

  assert {
    condition     = length(module.tunnel["dev"].public_hostnames) == 0
    error_message = "dev has no public hostname, so no outside uptime monitor (FR-017)."
  }
}

# The tokens live only in dev-vault, in ai/dev (FR-005, FR-006, FR-019; constitution VII).
run "tokens_only_in_the_dev_vault" {
  command = plan

  assert {
    condition = local.vault == {
      compartment_id = "ocid1.compartment.oc1..mock-dev"
      vault_id       = "ocid1.vault.oc1.eu-frankfurt-1.mock-dev"
      key_id         = "ocid1.key.oc1.eu-frankfurt-1.mock-dev-secrets"
    }
    error_message = "The tunnel token and pons-access-ci are written to dev-vault in ai/dev, never another vault."
  }

  assert {
    condition = (
      output.tunnel_token_secret_ids == { dev = "ocid1.vaultsecret.oc1.eu-frankfurt-1.dev-tunnel-token" } &&
      output.access_ci_secret_id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.dev-access-ci"
    )
    error_message = "Outputs give the secrets' ids, never their values (FR-018)."
  }
}

# --- US2: isolation (FR-001, FR-004; constitution IV) -------------------------------------------

run "dev_network_from_the_prod_module" {
  command = plan

  assert {
    condition     = module.network.vcn_cidr == "10.30.0.0/16"
    error_message = "dev's network is 10.30.0.0/16 (constitution, Technical Constraints; FR-001)."
  }

  assert {
    condition     = keys(module.network.subnet_ids) == ["dev"]
    error_message = "dev has exactly one private subnet, dev (FR-001)."
  }

  # Subnet privacy, the emptied default list and the absence of an internet gateway are the
  # network module's own invariants (modules/network/tests).
  assert {
    condition     = length(module.network.bastion_client_cidrs) == 1 && module.network.bastion_client_cidrs[0] == "192.0.2.1/32"
    error_message = "dev's bastion is closed, as prod's (constitution III)."
  }

  assert {
    condition     = module.network.nat_gateway_id == "ocid1.natgateway.oc1.eu-frankfurt-1.dev" && module.network.service_gateway_id == "ocid1.servicegateway.oc1.eu-frankfurt-1.dev"
    error_message = "dev's egress leaves through its own NAT gateway in ai/dev, never through prod (FR-001, research R7)."
  }
}

run "never_prod_or_uat" {
  command = plan

  assert {
    condition     = !contains(["10.10.0.0/16", "10.20.0.0/16"], module.network.vcn_cidr)
    error_message = "dev never uses prod's or uat's range (constitution IV)."
  }

  assert {
    condition     = data.oci_identity_compartments.dev.name == "dev" && local.compartment_id == "ocid1.compartment.oc1..mock-dev"
    error_message = "Everything dev builds is in ai/dev."
  }

  assert {
    condition     = module.server["dev"].settings.nsg_ids == toset(["ocid1.networksecuritygroup.oc1.eu-frankfurt-1.internal"])
    error_message = "The dev server is in internal only, never db-client or mysql: dev has no path to a database (constitution IV)."
  }
}

run "no_public_address_and_no_secret_in_boot_data" {
  command = plan

  assert {
    condition     = module.server["dev"].settings.assign_public_ip == "false" && module.server["dev"].settings.legacy_imds_off == true
    error_message = "The dev server has no public address and legacy metadata off (constitution III)."
  }

  assert {
    condition = (
      strcontains(base64decode(module.server["dev"].boot_data), "ocid1.vaultsecret.oc1.eu-frankfurt-1.dev-tunnel-token") &&
      !strcontains(base64decode(module.server["dev"].boot_data), "eyJ")
    )
    error_message = "Boot data names the dev tunnel token's secret OCID and holds no token (FR-003; constitution VII)."
  }
}

# --- US6: tags and alarms (FR-015; constitution X) ----------------------------------------------

run "tags_and_alarms" {
  command = plan

  assert {
    condition = (
      module.server["dev"].settings.tags["env"] == "dev" &&
      module.server["dev"].settings.tags["stack"] == "dev" &&
      module.server["dev"].settings.tags["role"] == "dev" &&
      module.server["dev"].settings.tags["managed_by"] == "terra"
    )
    error_message = "The dev server carries env, stack, role and managed_by (FR-002; constitution X)."
  }

  # The alarms' severity and runbook entry are the server module's own invariants.
  assert {
    condition     = length(module.server["dev"].alarm_ids) == 3
    error_message = "The dev server gets the same three alarms as a prod server: down, cpu, memory (FR-015)."
  }

  assert {
    condition     = output.alert_topic_id == "ocid1.onstopic.oc1.eu-frankfurt-1.dev-alerts"
    error_message = "dev alarms go to dev-alerts, never prod-alerts or uat-alerts (FR-015)."
  }
}

# --- US7: handover (FR-018) ---------------------------------------------------------------------

run "handover_outputs" {
  command = plan

  assert {
    condition = (
      output.ssh_hostnames == { dev = "ssh-dev.appliedintelligent.com" } &&
      output.code_hostname == "code.appliedintelligent.com" &&
      output.vscode_hostname == "vscode.appliedintelligent.com" &&
      output.inventory_tags == { env = "dev", stack = "dev", managed_by = "terra" }
    )
    error_message = "The handover lists the SSH, code and vscode hostnames and the inventory tags (FR-018)."
  }
}

# --- US8: the servers list refuses what would break isolation or cost (data-model.md Servers list)

run "rejects_a_second_server" {
  command = plan

  variables {
    servers = {
      dev  = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "dev" }
      dev2 = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "dev" }
    }
  }

  expect_failures = [var.servers]
}

run "rejects_a_role_other_than_dev" {
  command = plan

  variables {
    servers = { app = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "dev" } }
  }

  expect_failures = [var.servers]
}

run "rejects_two_cores" {
  command = plan

  variables {
    servers = { dev = { ocpus = 2, memory_gb = 6, boot_gb = 50, subnet = "dev" } }
  }

  expect_failures = [var.servers]
}

run "rejects_seven_gb" {
  command = plan

  variables {
    servers = { dev = { ocpus = 1, memory_gb = 7, boot_gb = 50, subnet = "dev" } }
  }

  expect_failures = [var.servers]
}

run "rejects_51_gb" {
  command = plan

  variables {
    servers = { dev = { ocpus = 1, memory_gb = 6, boot_gb = 51, subnet = "dev" } }
  }

  expect_failures = [var.servers]
}

run "rejects_another_subnet" {
  command = plan

  variables {
    servers = { dev = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app" } }
  }

  expect_failures = [var.servers]
}

run "rejects_a_ci_route_to_the_coding_interface" {
  command = plan

  variables {
    servers = {
      dev = {
        ocpus     = 1
        memory_gb = 6
        boot_gb   = 50
        subnet    = "dev"
        routes    = { code = { service = "http://localhost:3773", access = "people-and-ci" } }
      }
    }
  }

  expect_failures = [var.servers]
}

run "rejects_a_public_route" {
  command = plan

  variables {
    servers = {
      dev = {
        ocpus     = 1
        memory_gb = 6
        boot_gb   = 50
        subnet    = "dev"
        routes    = { code = { service = "http://localhost:3773", access = "public" } }
      }
    }
  }

  expect_failures = [var.servers]
}
