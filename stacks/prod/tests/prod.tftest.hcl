# Prod stack values on a plan with mocked providers (spec 003 FR-003, FR-011, FR-018; spec 004 FR-001
# to FR-005, FR-011 to FR-013, FR-018, FR-021, FR-022, FR-024, SC-009). Each module's own invariants
# are tested in modules/*/tests; here the prod values and the wiring are checked.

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
        id                  = "ocid1.vault.oc1.eu-frankfurt-1.mock-prod"
        display_name        = "prod-vault"
        management_endpoint = "https://mock-management.kms.eu-frankfurt-1.oraclecloud.com"
      }]
    }
  }

  mock_data "oci_kms_keys" {
    defaults = {
      keys = [{ id = "ocid1.key.oc1.eu-frankfurt-1.mock-prod-secrets", display_name = "prod-secrets-key" }]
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

  mock_resource "oci_vault_secret" {
    defaults = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock" }
  }

  mock_resource "oci_ons_notification_topic" {
    defaults = { id = "ocid1.onstopic.oc1.eu-frankfurt-1.mock" }
  }

  mock_resource "oci_core_network_security_group" {
    defaults = { id = "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.mock" }
  }

  mock_resource "oci_core_subnet" {
    defaults = { id = "ocid1.subnet.oc1.eu-frankfurt-1.mock" }
  }
}

override_data {
  override_during = plan
  target          = data.oci_vault_secrets.registry_fetch
  values          = { secrets = [{ id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.registry-fetch", secret_name = "pons-registry-fetch" }] }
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

mock_provider "betteruptime" {
  override_during = plan

  mock_resource "betteruptime_heartbeat" {
    defaults = { id = "123456", url = "https://uptime.betterstack.com/api/v1/heartbeat/mock-token" }
  }
}

variables {
  domains_file          = "tests/fixtures/domains-one.yaml"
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
  target          = data.oci_identity_compartments.prod
  values          = { compartments = [{ id = "ocid1.compartment.oc1..mock-prod", name = "prod" }] }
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
  target          = module.network.oci_core_subnet.this["app"]
  values          = { id = "ocid1.subnet.oc1.eu-frankfurt-1.app" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_subnet.this["data"]
  values          = { id = "ocid1.subnet.oc1.eu-frankfurt-1.data" }
}

override_resource {
  override_during = plan
  target          = module.network.oci_core_network_security_group.this["mysql"]
  values          = { id = "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.mysql" }
}

override_resource {
  override_during = plan
  target          = module.mysql.oci_mysql_mysql_db_system.this
  values          = { id = "ocid1.mysqldbsystem.oc1.eu-frankfurt-1.prod-mysql" }
}

override_resource {
  override_during = plan
  target          = module.alerts.oci_ons_notification_topic.this
  values          = { id = "ocid1.onstopic.oc1.eu-frankfurt-1.prod-alerts" }
}

# --- Network (spec 003) -------------------------------------------------------------------------

run "prod_ranges_and_names" {
  command = plan

  assert {
    condition     = module.network.vcn_cidr == "10.10.0.0/16"
    error_message = "Prod's network is 10.10.0.0/16 (constitution, Technical Constraints)."
  }

  assert {
    condition = (
      length(module.network.subnet_ids) == 2 &&
      contains(keys(module.network.subnet_ids), "app") &&
      contains(keys(module.network.subnet_ids), "data")
    )
    error_message = "Prod has exactly an app and a data subnet (FR-003)."
  }

  assert {
    condition     = toset(keys(module.network.nsg_ids)) == toset(["internal", "db-client", "mysql"])
    error_message = "Prod has the internal, db-client and mysql groups."
  }
}

run "prod_bastion_placeholder" {
  command = plan

  assert {
    condition     = module.network.bastion_client_cidrs == tolist(["192.0.2.1/32"])
    error_message = "Prod's bastion stays closed: only the documentation address 192.0.2.1/32 (FR-011)."
  }
}

# --- US1: the servers list (spec 004) -----------------------------------------------------------

run "servers_as_planned" {
  command = plan

  assert {
    condition     = toset(keys(module.server)) == toset(["app", "workers"])
    error_message = "Prod has exactly the app and workers servers (FR-001)."
  }

  assert {
    condition = (
      module.server["app"].settings.ocpus == 1 && module.server["app"].settings.memory_gb == 6 && module.server["app"].settings.boot_gb == 50 &&
      module.server["workers"].settings.ocpus == 1 && module.server["workers"].settings.memory_gb == 6 && module.server["workers"].settings.boot_gb == 50
    )
    error_message = "app is 1 core, 6 GB, 50 GB; workers is 1 core, 6 GB, 50 GB (FR-001, SC-001; 50 GB since 2026-12-10)."
  }

  assert {
    condition = (
      module.server["app"].settings.subnet_id == "ocid1.subnet.oc1.eu-frankfurt-1.app" &&
      module.server["workers"].settings.subnet_id == "ocid1.subnet.oc1.eu-frankfurt-1.data"
    )
    error_message = "app is in the app subnet, workers in the data subnet (FR-005)."
  }

  assert {
    condition = alltrue([
      for s in module.server : toset(s.settings.nsg_ids) == toset([
        "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.internal",
        "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.db-client",
      ])
    ])
    error_message = "app and workers join internal and db-client (FR-005)."
  }

  assert {
    condition     = alltrue([for s in module.server : s.settings.assign_public_ip == "false" && s.settings.legacy_imds_off])
    error_message = "No prod server has a public IP or the legacy metadata endpoint (FR-006, SC-002)."
  }

  assert {
    condition     = alltrue([for s in module.server : s.settings.availability_domain == "Xyz1:EU-FRANKFURT-1-AD-1"])
    error_message = "Servers go to the first availability domain unless the retry loop moves them."
  }
}

run "over_cores" {
  command = plan
  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app     = { ocpus = 2, memory_gb = 6, boot_gb = 50, subnet = "app", db_client = true }
      workers = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "data", db_client = true }
    }
  }
  expect_failures = [var.servers]
}

run "over_memory" {
  command = plan
  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app     = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app", db_client = true }
      workers = { ocpus = 1, memory_gb = 7, boot_gb = 50, subnet = "data", db_client = true }
    }
  }
  expect_failures = [var.servers]
}

# Each disk is valid; the total (201 GB) is not.
run "over_disk" {
  command = plan
  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app     = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app", db_client = true }
      workers = { ocpus = 1, memory_gb = 6, boot_gb = 151, subnet = "data", db_client = true }
    }
  }
  expect_failures = [var.servers]
}

run "boot_too_small" {
  command = plan
  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app = { ocpus = 1, memory_gb = 6, boot_gb = 49, subnet = "app" }
    }
  }
  expect_failures = [var.servers]
}

run "bad_ratio" {
  command = plan
  variables {
    free_memory_gb = 24
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app = { ocpus = 1, memory_gb = 65, boot_gb = 50, subnet = "app" }
    }
  }
  expect_failures = [var.servers]
}

run "duplicate_hostname" {
  command = plan
  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app = {
        ocpus  = 1, memory_gb = 6, boot_gb = 50, subnet = "app"
        routes = { grafana = { service = "http://localhost:3000", access = "people" } }
      }
      workers = {
        ocpus  = 1, memory_gb = 6, boot_gb = 50, subnet = "data"
        routes = { grafana = { service = "http://localhost:3000", access = "people" } }
      }
    }
  }
  expect_failures = [var.servers]
}

run "raised_limits_allow" {
  command = plan

  variables {
    free_ocpus     = 4
    free_memory_gb = 24
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app     = { ocpus = 2, memory_gb = 12, boot_gb = 50, subnet = "app", db_client = true }
      workers = { ocpus = 2, memory_gb = 12, boot_gb = 50, subnet = "data", db_client = true }
    }
  }

  assert {
    condition     = module.server["app"].settings.ocpus == 2 && module.server["workers"].settings.memory_gb == 12
    error_message = "With a confirmed larger allowance the same list plans (constitution II)."
  }
}

# SC-009: a third server needs a servers-list change only; everything per server follows.
run "third_server_derives" {
  command = plan

  variables {
    free_ocpus     = 4
    free_memory_gb = 24
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app     = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app", db_client = true }
      workers = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "data", db_client = true }
      ci      = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app" }
    }
  }

  assert {
    condition     = toset(keys(module.server)) == toset(["app", "workers", "ci"]) && toset(keys(module.tunnel)) == toset(["app", "workers", "ci"])
    error_message = "The new entry gets a server and a tunnel."
  }

  assert {
    condition     = toset(module.server["ci"].settings.nsg_ids) == toset(["ocid1.networksecuritygroup.oc1.eu-frankfurt-1.internal"])
    error_message = "A server that is not a db client joins internal only (spec 003)."
  }

  assert {
    condition = (
      module.tunnel["ci"].hostnames == { "ssh-ci" = "ssh-ci.appliedintelligent.com" } &&
      toset(keys(module.tunnel["ci"].access_app_ids)) == toset(["ssh-ci"])
    )
    error_message = "The new server gets ssh-<role> behind Access."
  }

  assert {
    condition     = length(module.server["ci"].alarm_ids) == 3
    error_message = "The new server gets its three alarms (constitution X)."
  }

  assert {
    condition     = module.tunnel["ci"].down_alert_id != null
    error_message = "The new server's tunnel gets its tunnel-down alert (constitution X)."
  }
}

# --- US3: no credential in boot data ------------------------------------------------------------

run "no_secret_in_boot_data" {
  command = plan

  assert {
    condition = alltrue([
      for s in module.server :
      !strcontains(base64decode(s.boot_data), "bW9jay10dW5uZWwtc2VjcmV0") &&
      !strcontains(base64decode(s.boot_data), "eyJ") &&
      !strcontains(base64decode(s.boot_data), "mock-client-secret-value") &&
      strcontains(base64decode(s.boot_data), "ocid1.vaultsecret.")
    ])
    error_message = "Boot data holds the token secret's OCID and no tunnel or service-token secret (FR-008, SC-003)."
  }
}

# --- US4 and US5: routes and Access -------------------------------------------------------------

run "routes_and_access" {
  command = plan

  assert {
    condition = (
      module.tunnel["app"].routes["@"].hostname == "appliedintelligent.com" &&
      module.tunnel["app"].routes["@"].service == "http://localhost:80" &&
      module.tunnel["app"].routes["@"].access == "public" &&
      module.tunnel["app"].routes["staging"].hostname == "staging.appliedintelligent.com" &&
      module.tunnel["app"].routes["staging"].service == "http://localhost:80" &&
      module.tunnel["app"].routes["staging"].access == "public"
    )
    error_message = "The main and staging sites route to the app server's web port, public (FR-011, FR-013)."
  }

  assert {
    condition = (
      module.tunnel["app"].routes["ssh-app"].service == "ssh://localhost:22" &&
      module.tunnel["app"].routes["ssh-app"].access == "people-and-ci" &&
      module.tunnel["workers"].routes["ssh-workers"].service == "ssh://localhost:22" &&
      module.tunnel["workers"].routes["ssh-workers"].access == "people-and-ci" &&
      module.tunnel["workers"].routes["grafana"].service == "http://localhost:3000" &&
      module.tunnel["workers"].routes["grafana"].access == "people"
    )
    error_message = "SSH admits people and CI; grafana admits people only, on the workers server (FR-011, FR-012)."
  }

  assert {
    condition = (
      toset(keys(module.tunnel["app"].access_app_ids)) == toset(["ssh-app", "auth-admin"]) &&
      toset(keys(module.tunnel["workers"].access_app_ids)) == toset(["ssh-workers", "grafana"])
    )
    error_message = "Access applications exist exactly for ssh-app, auth-admin (spec 014), ssh-workers and grafana; the sites and auth have none (FR-012, FR-013)."
  }

  assert {
    condition = toset(flatten([for t in module.tunnel : values(t.hostnames)])) == toset([
      "appliedintelligent.com", "staging.appliedintelligent.com", "ssh-app.appliedintelligent.com",
      "ssh-workers.appliedintelligent.com", "grafana.appliedintelligent.com",
      "auth.appliedintelligent.com", "auth-admin.appliedintelligent.com",
      "lumen-api.appliedintelligent.com", "lumen-api-staging.appliedintelligent.com",
    ])
    error_message = "Prod owns exactly the nine hostnames global accepts: seven fixed, and lumen's two API names derived from stacks/products.yaml (FR-014, spec 014 FR-005, spec 016 FR-005)."
  }
}

# --- Spec 014: the shared login service's addresses ---------------------------------------------
# Only module outputs can be asserted here; modules/tunnel/tests proves the ingress order and that a
# people route's Access application admits only the owner.

run "auth_is_public_on_app" {
  command = plan

  assert {
    condition = (
      module.tunnel["app"].routes["auth"].hostname == "auth.appliedintelligent.com" &&
      module.tunnel["app"].routes["auth"].service == "http://localhost:80" &&
      module.tunnel["app"].routes["auth"].access == "public" &&
      contains(module.tunnel["app"].public_hostnames, "auth.appliedintelligent.com") &&
      !contains(keys(module.tunnel["app"].access_app_ids), "auth")
    )
    error_message = "auth routes to the app server's web port, public, with no Access application (spec 014 FR-001, FR-004)."
  }
}

run "auth_admin_owner_only" {
  command = plan

  assert {
    condition = (
      module.tunnel["app"].routes["auth-admin"].hostname == "auth-admin.appliedintelligent.com" &&
      module.tunnel["app"].routes["auth-admin"].service == "http://localhost:80" &&
      module.tunnel["app"].routes["auth-admin"].access == "people" &&
      contains(keys(module.tunnel["app"].access_app_ids), "auth-admin") &&
      !contains(module.tunnel["app"].public_hostnames, "auth-admin.appliedintelligent.com")
    )
    error_message = "auth-admin routes to the same web port behind an Access application for people only: the owner, not CI (spec 014 FR-002)."
  }
}

# --- US6: outside monitors start paused; spec 014: one switch per address ---------------------

run "monitors_paused" {
  command = plan

  assert {
    condition = module.site_monitors.paused == {
      "appliedintelligent.com"           = false
      "staging.appliedintelligent.com"   = false
      "auth.appliedintelligent.com"      = true
      "lumen-api.appliedintelligent.com" = true
    }
    error_message = "Each monitored address has one outside monitor, paused until it is served; the main and staging sites serve pons's holding page (FR-018, FR-022; spec 014 FR-008, FR-010; spec 016 FR-008)."
  }
}

run "one_site_switched_on" {
  command = plan

  variables {
    site_monitors_enabled = { "auth.appliedintelligent.com" = true }
  }

  assert {
    condition = module.site_monitors.paused == {
      "appliedintelligent.com"           = true
      "staging.appliedintelligent.com"   = true
      "auth.appliedintelligent.com"      = false
      "lumen-api.appliedintelligent.com" = true
    }
    error_message = "Switching one address on unpauses only its monitor (spec 014 FR-008, SC-006)."
  }
}

run "unknown_site_switch_fails" {
  command = plan

  variables {
    site_monitors_enabled = { "auth.appliedintelligent.co" = true }
  }

  expect_failures = [var.site_monitors_enabled]
}

run "sign_in_monitor" {
  command = plan

  assert {
    condition = (
      module.site_monitors.checks["auth.appliedintelligent.com"].url == "https://auth.appliedintelligent.com/health/ready" &&
      module.site_monitors.checks["auth.appliedintelligent.com"].monitor_type == "keyword" &&
      module.site_monitors.checks["auth.appliedintelligent.com"].required_keyword == "\"UP\"" &&
      startswith(module.site_monitors.checks["auth.appliedintelligent.com"].name, "CRITICAL sign-in-down auth.appliedintelligent.com ")
    )
    error_message = "The sign-in monitor checks Keycloak's readiness page for \"UP\" and names runbook sign-in-down (spec 014 FR-006, FR-010; research R3)."
  }

  assert {
    condition = alltrue([
      for h in ["appliedintelligent.com", "staging.appliedintelligent.com"] :
      module.site_monitors.checks[h].url == "https://${h}/" &&
      module.site_monitors.checks[h].monitor_type == "status" &&
      startswith(module.site_monitors.checks[h].name, "CRITICAL site-down ${h} ")
    ])
    error_message = "The apex and staging monitors keep their spec 004 check (spec 014 FR-009)."
  }
}

# --- Spec 016: product API addresses and their monitor (US1, US4, US5) ---------------------------

run "product_api_routes" {
  command = plan

  assert {
    condition = alltrue([
      for l in ["lumen-api", "lumen-api-staging"] :
      module.tunnel["app"].routes[l].hostname == "${l}.appliedintelligent.com" &&
      module.tunnel["app"].routes[l].service == "http://localhost:80" &&
      module.tunnel["app"].routes[l].access == "public" &&
      contains(module.tunnel["app"].public_hostnames, "${l}.appliedintelligent.com") &&
      !contains(keys(module.tunnel["app"].access_app_ids), l)
    ])
    error_message = "lumen-api and lumen-api-staging route to the app server's web port, public, with no Access application (spec 016 FR-002; data-model.md API route.service, API route.access)."
  }

  assert {
    condition     = length([for l in keys(module.tunnel["workers"].routes) : l if startswith(l, "lumen")]) == 0
    error_message = "Product APIs are served by app only (research R4)."
  }

  assert {
    condition = output.product_apis["lumen"] == {
      production = "lumen-api.appliedintelligent.com"
      staging    = "lumen-api-staging.appliedintelligent.com"
      monitor    = { url = "https://lumen-api.appliedintelligent.com/health", keyword = "\"status\":\"ok\"" }
    }
    error_message = "product_apis gives pons each product's API names and the monitor's check (research R10)."
  }
}

run "product_label_clash" {
  command = plan

  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app" }
      workers = {
        ocpus  = 1, memory_gb = 6, boot_gb = 50, subnet = "data"
        routes = { "lumen-api" = { service = "http://localhost:3000", access = "people" } }
      }
    }
  }

  expect_failures = [output.product_apis]
}

run "product_server_missing" {
  command = plan

  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      workers = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "data" }
    }
  }

  expect_failures = [output.product_apis]
}

run "product_api_monitor" {
  command = plan

  assert {
    condition = (
      module.site_monitors.checks["lumen-api.appliedintelligent.com"].url == "https://lumen-api.appliedintelligent.com/health" &&
      module.site_monitors.checks["lumen-api.appliedintelligent.com"].monitor_type == "keyword" &&
      module.site_monitors.checks["lumen-api.appliedintelligent.com"].required_keyword == "\"status\":\"ok\"" &&
      startswith(module.site_monitors.checks["lumen-api.appliedintelligent.com"].name, "CRITICAL api-down lumen-api.appliedintelligent.com managed_by=terra env=prod stack=prod role=app")
    )
    error_message = "The production API monitor checks /health for \"status\":\"ok\" and names runbook api-down (spec 016 FR-007, FR-009; data-model.md API monitor.URL, API monitor.type, API monitor.name)."
  }

  assert {
    condition = length(setintersection(keys(module.site_monitors.checks), [
      "lumen-api-staging.appliedintelligent.com", "lumen.appliedintelligent.com", "lumen-staging.appliedintelligent.com",
    ])) == 0
    error_message = "The staging API and the web apps get no monitor (spec 016 FR-017, constitution X exception)."
  }
}

run "product_monitor_switch" {
  command = plan

  variables {
    site_monitors_enabled = { "lumen-api.appliedintelligent.com" = true }
  }

  assert {
    condition = module.site_monitors.paused == {
      "appliedintelligent.com"           = true
      "staging.appliedintelligent.com"   = true
      "auth.appliedintelligent.com"      = true
      "lumen-api.appliedintelligent.com" = false
    }
    error_message = "The product's own switch unpauses only its monitor (spec 016 FR-008; data-model.md API monitor.switch)."
  }
}

run "monitor_budget_full" {
  command = plan

  variables {
    products_file = "tests/fixtures/products-four.yaml"
  }

  assert {
    condition     = length(module.site_monitors.checks) == 7
    error_message = "Four products and three sites make seven monitors; with three elsewhere, ten: the free limit is allowed."
  }
}

run "monitor_budget_exceeded" {
  command = plan

  variables {
    products_file = "tests/fixtures/products-many.yaml"
  }

  expect_failures = [output.product_apis]
}

run "rejects_free_monitors_0" {
  command = plan
  variables {
    betterstack_free_monitors = 0
  }
  expect_failures = [var.betterstack_free_monitors]
}

run "rejects_monitors_elsewhere_negative" {
  command = plan
  variables {
    betterstack_monitors_elsewhere = -1
  }
  expect_failures = [var.betterstack_monitors_elsewhere]
}

run "monitor_only_on_public_routes" {
  command = plan

  variables {
    # Its own servers serve neither site, so no switch can name them.
    site_monitors_enabled = {}
    servers = {
      app = { ocpus = 1, memory_gb = 6, boot_gb = 50, subnet = "app" }
      workers = {
        ocpus  = 1, memory_gb = 6, boot_gb = 50, subnet = "data"
        routes = { grafana = { service = "http://localhost:3000", access = "people", monitor = { path = "/api/health" } } }
      }
    }
  }

  expect_failures = [var.servers]
}

# --- Spec 009: the monitoring heartbeat ---------------------------------------------------------

run "heartbeat_paused_by_default" {
  command = plan

  assert {
    condition     = module.monitoring_heartbeat.paused == true
    error_message = "The heartbeat is created paused until Alertmanager sends signals (spec 009 FR-004)."
  }
}

run "heartbeat_switch_on" {
  command = plan

  variables {
    monitoring_heartbeat_enabled = true
  }

  assert {
    condition     = module.monitoring_heartbeat.paused == false
    error_message = "monitoring_heartbeat_enabled = true switches the heartbeat on (spec 009 FR-005)."
  }
}

run "heartbeat_handover" {
  command = plan

  assert {
    condition     = output.monitoring_heartbeat_secret_id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock"
    error_message = "pons gets the id of the heartbeat secret (spec 009 FR-009)."
  }

  assert {
    condition     = !strcontains(jsonencode(output.monitoring_heartbeat_secret_id), "mock-token")
    error_message = "The handover output never carries the address (spec 009 FR-009)."
  }
}

# --- Spec 013: backup heartbeats (data-model.md Backup check) -----------------------------------

run "backup_nightly_timing" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["mysql_prod", "mysql_staging", "postgres_prod", "postgres_staging"] :
      module.backup_heartbeat[k].period_seconds == 86400 && module.backup_heartbeat[k].alert_after_seconds == 108000
    ])
    error_message = "Each nightly backup check expects a signal every 24 h and alerts after 30 h of silence (spec 013 FR-002)."
  }
}

run "backup_weekly_monthly_timing" {
  command = plan

  assert {
    condition     = module.backup_heartbeat["settings_export"].period_seconds == 604800 && module.backup_heartbeat["settings_export"].alert_after_seconds == 691200
    error_message = "The settings export check expects a signal every 7 days and alerts after 8 days (spec 013 FR-002)."
  }

  assert {
    condition     = module.backup_heartbeat["restore_drill"].period_seconds == 2678400 && module.backup_heartbeat["restore_drill"].alert_after_seconds == 2851200
    error_message = "The restore drill check expects a signal every 31 days and alerts after 33 days (spec 013 FR-002)."
  }
}

run "backup_paused_by_default" {
  command = plan

  assert {
    condition     = length(module.backup_heartbeat) == 6
    error_message = "Exactly six backup checks (spec 013 FR-001)."
  }

  assert {
    condition     = alltrue([for k, m in module.backup_heartbeat : m.paused == true])
    error_message = "Every backup check is created paused (spec 013 FR-004)."
  }
}

run "backup_switch_on_one" {
  command = plan

  variables {
    backup_heartbeats_enabled = { postgres_prod = true }
  }

  assert {
    condition     = module.backup_heartbeat["postgres_prod"].paused == false
    error_message = "Its own key switches a backup check on (spec 013 FR-005)."
  }

  assert {
    condition     = alltrue([for k, m in module.backup_heartbeat : m.paused == true if k != "postgres_prod"])
    error_message = "Switching one check on leaves the other five paused (spec 013 FR-005)."
  }

  assert {
    condition = (
      module.backup_heartbeat["postgres_prod"].period_seconds == 86400 &&
      module.backup_heartbeat["postgres_prod"].alert_after_seconds == 108000 &&
      startswith(module.backup_heartbeat["postgres_prod"].name, "CRITICAL backup-silent prod postgres backup ")
    )
    error_message = "Switching on changes nothing but the paused state (spec 013 FR-005)."
  }
}

run "backup_switch_typo_refused" {
  command = plan

  variables {
    backup_heartbeats_enabled = { mysql_prd = true }
  }

  expect_failures = [var.backup_heartbeats_enabled]
}

run "backup_handover" {
  command = plan

  assert {
    condition = local.backup_heartbeats["mysql_prod"].secret_name == "pons-betterstack-backup-mysql-prod" && (
      local.backup_heartbeats["mysql_staging"].secret_name == "pons-betterstack-backup-mysql-staging") && (
      local.backup_heartbeats["postgres_prod"].secret_name == "pons-betterstack-backup-postgres-prod") && (
      local.backup_heartbeats["postgres_staging"].secret_name == "pons-betterstack-backup-postgres-staging") && (
      local.backup_heartbeats["settings_export"].secret_name == "pons-betterstack-settings-export") && (
    local.backup_heartbeats["restore_drill"].secret_name == "pons-betterstack-restore-drill")
    error_message = "Each address goes to its own secret, named as bootstrap lets pons read it (spec 013 FR-008, FR-010)."
  }

  assert {
    condition = (
      toset(keys(output.backup_heartbeat_secret_ids)) == toset(keys(local.backup_heartbeats)) &&
      alltrue([for k, id in output.backup_heartbeat_secret_ids : id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock"])
    )
    error_message = "pons gets each check's secret id, by job (spec 013 FR-009)."
  }

  assert {
    condition     = !strcontains(jsonencode(output.backup_heartbeat_secret_ids), "mock-token")
    error_message = "The handover output never carries an address (spec 013 FR-009)."
  }
}

run "heartbeats_within_free_allowance" {
  command = plan

  variables {
    betterstack_free_heartbeats = 6
  }

  expect_failures = [output.backup_heartbeat_secret_ids]
}

run "backup_names" {
  command = plan

  assert {
    condition = (
      module.backup_heartbeat["mysql_prod"].name == "CRITICAL backup-silent prod mysql backup managed_by=terra env=prod stack=prod role=backup" &&
      module.backup_heartbeat["mysql_staging"].name == "WARNING backup-silent staging mysql backup managed_by=terra env=prod stack=prod role=backup" &&
      module.backup_heartbeat["postgres_prod"].name == "CRITICAL backup-silent prod postgres backup managed_by=terra env=prod stack=prod role=backup" &&
      module.backup_heartbeat["postgres_staging"].name == "WARNING backup-silent staging postgres backup managed_by=terra env=prod stack=prod role=backup" &&
      module.backup_heartbeat["settings_export"].name == "WARNING backup-silent settings export managed_by=terra env=prod stack=prod role=backup" &&
      module.backup_heartbeat["restore_drill"].name == "WARNING backup-silent restore drill managed_by=terra env=prod stack=prod role=backup"
    )
    error_message = "Each check names its severity, runbook entry backup-silent and the tag marker (spec 013 FR-006)."
  }
}

# --- FR-024: tags -------------------------------------------------------------------------------

run "tags" {
  command = plan

  assert {
    condition = alltrue([
      for k, s in module.server :
      s.settings.tags["env"] == "prod" && s.settings.tags["stack"] == "prod" && s.settings.tags["role"] == k && s.settings.tags["managed_by"] == "terra"
    ])
    error_message = "Every server carries env, stack, role and managed_by = terra (constitution X, FR-024)."
  }
}

# --- US7: the retry loop's offset moves new servers ---------------------------------------------

run "availability_domain_offset_moves_servers" {
  command = plan

  variables {
    availability_domain_offset = 1
  }

  assert {
    condition     = alltrue([for s in module.server : s.settings.availability_domain == "Xyz1:EU-FRANKFURT-1-AD-2"])
    error_message = "availability_domain_offset = 1 selects the second availability domain (research R7)."
  }
}

# --- Main database (spec 006) -------------------------------------------------------------------

run "mysql_wiring" {
  command = plan

  assert {
    condition = (
      module.mysql.endpoint.host == "10.10.2.20" &&
      module.mysql.endpoint.port == 3306
    )
    error_message = "The main database must be at 10.10.2.20:3306 in the data subnet (spec 006 FR-003)."
  }

  assert {
    condition     = module.mysql.endpoint == output.mysql_endpoint
    error_message = "mysql_endpoint must be the module's endpoint (data-model.md Outputs)."
  }

  assert {
    condition = (
      output.mysql_admin_secret_id == module.mysql.admin_secret_id &&
      output.mysql_id == module.mysql.id
    )
    error_message = "mysql_admin_secret_id and mysql_id must be the module's ids (data-model.md Outputs)."
  }
}

run "mysql_only_from_db_client" {
  command = plan

  # The database is in the mysql NSG only. That NSG's single rule (3306 from db-client) is proved
  # by modules/network/tests run "mysql_only_from_db_client" (spec 003 FR-008; spec 006 FR-011).
  assert {
    condition     = module.mysql.nsg_ids == toset([module.network.nsg_ids["mysql"]]) && module.network.nsg_ids["mysql"] == "ocid1.networksecuritygroup.oc1.eu-frankfurt-1.mysql"
    error_message = "The main database must be in prod's mysql NSG and no other (spec 006 FR-002, FR-011)."
  }

  # Today's db-client members: app and workers (spec 004).
  assert {
    condition     = var.servers["app"].db_client && var.servers["workers"].db_client
    error_message = "app and workers must both be db-client members, the database's only clients (spec 006 FR-011)."
  }
}

run "mysql_window_input" {
  command = plan

  variables {
    mysql_maintenance_window_start = "Sunday 05:00"
  }

  expect_failures = [var.mysql_maintenance_window_start]
}

# --- Media storage (spec 007) ---------------------------------------------------------------------

run "media" {
  command = plan

  # The other half of these names is bootstrap/identities.tf (storage_secrets): each key and its
  # vault secret name the bucket, so the two must never drift apart (research R9).
  assert {
    condition     = output.media_buckets == { prod = "ai-media-prod", staging = "ai-media-staging" }
    error_message = "The media buckets must be ai-media-prod and ai-media-staging, as in bootstrap's storage_secrets (spec 007 FR-001)."
  }

  # Prod keeps versions for 30 days; both abandon unfinished uploads after 7 days (spec 007 FR-008
  # to FR-010a). The module's own tests check each rule's every field.
  assert {
    condition = jsonencode(module.media.settings.buckets) == jsonencode({
      prod = {
        name        = "ai-media-prod"
        access_type = "NoPublicAccess"
        versioning  = "Enabled"
        rules       = ["multipart-uploads ABORT 7 DAYS", "previous-object-versions DELETE 30 DAYS"]
      }
      staging = {
        name        = "ai-media-staging"
        access_type = "NoPublicAccess"
        versioning  = "Disabled"
        rules       = ["multipart-uploads ABORT 7 DAYS"]
      }
    })
    error_message = "Prod: private, versioned, 30-day versions and 7-day uploads; staging: private, unversioned, 7-day uploads only (spec 007 FR-002, FR-008 to FR-010a)."
  }

  assert {
    condition = (
      module.media.settings.alarm_destinations == tolist(["ocid1.onstopic.oc1.eu-frankfurt-1.prod-alerts"]) &&
      endswith(module.media.settings.alarm_query, "> 16106127360")
    )
    error_message = "The media storage alarm fires at 15 GiB to prod-alerts (spec 007 FR-016)."
  }

  # No key in any output (spec 007 FR-014): the media outputs are names and addresses, not sensitive.
  assert {
    condition = (
      !issensitive(output.media_buckets) && !issensitive(output.media_s3_endpoint) && !issensitive(output.object_storage_namespace) &&
      startswith(output.media_s3_endpoint, "https://mockns.compat.objectstorage.") &&
      alltrue([for v in concat(values(output.media_buckets), [output.media_s3_endpoint, output.object_storage_namespace]) :
      !can(regex("(?i)secret|access_key|key_id", v))])
    )
    error_message = "Media outputs are names and the endpoint only; no key or secret (spec 007 FR-014)."
  }
}

# Spec 012 US5: alert mail is watched by alarms that do not travel by alert mail.
run "alert_mail_alarms_go_to_prod_alerts" {
  command = plan

  assert {
    condition = (
      length(module.mail_alarms.destinations) == 6 &&
      alltrue([for d in values(module.mail_alarms.destinations) : tolist(d) == tolist(["ocid1.onstopic.oc1.eu-frankfurt-1.prod-alerts"])])
    )
    error_message = "Six alert mail alarms, all to the prod-alerts topic (spec 012 FR-012 to FR-014)."
  }
}

# --- Spec 017: every unused subdomain reaches app's web proxy (US1, US3) --------------------------

run "wildcard_on_app_only" {
  command = plan

  assert {
    condition = (
      module.tunnel["app"].wildcard_hostnames == { "appliedintelligent.com" = ["*.appliedintelligent.com"] } &&
      module.tunnel["workers"].wildcard_hostnames == {}
    )
    error_message = "app, and only app, serves the wildcard; the apex stays an exact route (spec 017 FR-002, FR-003)."
  }

  assert {
    condition     = output.site_domains == { "appliedintelligent.com" = ["*.appliedintelligent.com"] }
    error_message = "site_domains tells pons which domains reach its web proxy."
  }

  assert {
    condition = toset(keys(module.site_monitors.paused)) == toset([
      "appliedintelligent.com", "staging.appliedintelligent.com", "auth.appliedintelligent.com", "lumen-api.appliedintelligent.com",
    ])
    error_message = "The wildcard adds no outside monitor (spec 017 FR-013)."
  }
}

run "second_domain_is_one_entry" {
  command = plan

  variables {
    domains_file = "tests/fixtures/domains-two.yaml"
  }

  assert {
    condition = module.tunnel["app"].wildcard_hostnames == {
      "appliedintelligent.com" = ["*.appliedintelligent.com"]
      "second.example"         = ["*.second.example", "second.example"]
    }
    error_message = "A second entry adds its wildcard and apex, without global's state; a retired one has no route (spec 017 SC-004)."
  }
}

run "rejects_an_apex_that_is_an_exact_route" {
  command = plan

  variables {
    domains_file = "tests/fixtures/domains-apex-clash.yaml"
  }

  expect_failures = [output.site_domains]
}

# --- Spec 015: private repositories and their handover (US4, FR-017); spec 017: site images ---

run "registry_private_repositories" {
  command = plan

  assert {
    condition = (
      length(module.registry.repositories) == 2 &&
      output.registry_repositories == { pons-test = "mockns/fabrica/pons-test", sites = "mockns/fabrica/sites" } &&
      output.registry_host == "ocir.eu-frankfurt-1.oci.oraclecloud.com"
    )
    error_message = "prod holds exactly two repositories in Frankfurt: fabrica/pons-test (spec 015 FR-003) and fabrica/sites (spec 017 FR-011)."
  }

  assert {
    condition     = output.registry_fetch_secret_id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.registry-fetch"
    error_message = "pons gets the id of the fetching secret, found by name (spec 015 FR-017)."
  }
}
