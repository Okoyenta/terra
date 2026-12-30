# Global stack invariants on a plan with mocked providers (spec 002 US1). The exactly-one-budget
# check is also the guard that the budget is never removed from code (constitution II).

mock_provider "oci" {
  override_during = plan

  # The uat vault and key, found by name for the permanent uat pieces (spec 005 research R1).
  mock_data "oci_kms_vaults" {
    defaults = {
      vaults = [{
        id                  = "ocid1.vault.oc1.eu-frankfurt-1.mock-uat"
        display_name        = "uat-vault"
        management_endpoint = "https://mock-uat-management.kms.eu-frankfurt-1.oraclecloud.com"
      }]
    }
  }

  mock_data "oci_kms_keys" {
    defaults = {
      keys = [{ id = "ocid1.key.oc1.eu-frankfurt-1.mock-uat-secrets", display_name = "uat-secrets-key" }]
    }
  }

  mock_resource "oci_vault_secret" {
    defaults = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock" }
  }

  mock_resource "oci_ons_notification_topic" {
    defaults = { id = "ocid1.onstopic.oc1.eu-frankfurt-1.mock-uat" }
  }

  mock_resource "oci_email_dkim" {
    defaults = {
      dns_subdomain_name = "terra-202612._domainkey.alerts.appliedintelligent.com"
      cname_record_value = "terra-202612.alerts.appliedintelligent.com.dkim.fra1.oracleemaildelivery.com"
    }
  }
}

mock_provider "cloudflare" {
  override_during = plan

  mock_resource "cloudflare_zero_trust_tunnel_cloudflared" {
    defaults = { id = "5d1c2b3a-4e5f-4a6b-8c7d-9e0f1a2b3c4d" }
  }

  mock_resource "cloudflare_zero_trust_access_service_token" {
    defaults = { client_secret = "mock-client-secret-value", client_id = "mock-client-id.access" }
  }

  # The real *.pages.dev name, maybe suffixed (spec 008 research R6).
  mock_resource "cloudflare_pages_project" {
    defaults = { subdomain = "mock-x1.pages.dev" }
  }
}

mock_provider "random" {
  override_during = plan

  mock_resource "random_bytes" {
    defaults = { base64 = "bW9jay10dW5uZWwtc2VjcmV0LW1vY2stdHVubmVsLXNlY3JldA==" }
  }
}

mock_provider "http" {}

variables {
  domains_file          = "tests/fixtures/domains-one.yaml"
  tenancy_ocid          = "ocid1.tenancy.oc1..mock"
  region                = "eu-frankfurt-1"
  alert_email           = "owner@example.com"
  cloudflare_account_id = "0123456789abcdef0123456789abcdef"
  cloudflare_read_token = "mock-token"
}

# The live zone and record reads return nested lists a mock cannot fill, so module.domains is
# overridden and module.dns's read is left empty; both guards are tested in their own modules.
override_module {
  target  = module.domains
  outputs = { domain_names = ["appliedintelligent.com"] }
}

override_data {
  target = module.dns["appliedintelligent.com"].data.cloudflare_dns_records.live[0]
  values = {}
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

override_data {
  override_during = plan
  target          = data.oci_identity_compartments.prod
  values          = { compartments = [{ id = "ocid1.compartment.oc1..mock-prod", name = "prod" }] }
}

# Mock providers cannot import; the adopted objects are overridden instead.
override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_zone.this
  values = { id = "03ae8100378edd2e7c4174de49984350" }
}

override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_dns_record.this
}

override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_zone_setting.this
}

run "exactly_one_20_usd_budget_with_the_four_alerts" {
  command = plan

  assert {
    condition     = module.budget.alert_rule_ids != null && length(module.budget.alert_rule_ids) == 4
    error_message = "The tenancy budget must exist with exactly four alerts (constitution II, FR-002)."
  }

  assert {
    condition     = toset(keys(module.budget.alert_rule_ids)) == toset(["any-spend", "half", "exceeded", "forecast"])
    error_message = "The four alerts are any-spend (1 USD), half (50 %), exceeded (100 %) and forecast (100 %)."
  }
}

run "rejects_bad_alert_email" {
  command = plan

  variables {
    alert_email = "nobody"
  }

  expect_failures = [var.alert_email]
}

run "domains_are_wired_and_outputs_keyed_by_name" {
  command = plan

  assert {
    condition     = toset(keys(output.zone_ids)) == toset(["appliedintelligent.com"])
    error_message = "zone_ids is keyed by domain name (contracts/global-outputs.md)."
  }

  assert {
    condition     = toset(output.domain_names) == toset(["appliedintelligent.com"])
    error_message = "domain_names lists the managed domains (contracts/global-outputs.md)."
  }

  assert {
    condition     = length(local.import_records) == 7 && length(local.import_settings) == 2
    error_message = "The inventoried records still in use (customer, 3 MX, 3 TXT) and the two settings are imported; the apex moved to prod (spec 004) and 13 unused records were removed."
  }
}

# Spec 004 R6, FR-013, FR-014: the apex belongs to prod's app tunnel, and global accepts exactly
# the five prod tunnel hostnames.
run "prod_owns_the_tunnel_hostnames" {
  command = plan

  assert {
    condition = length([
      for r in values(local.domain_appliedintelligent_com.records) : r
      if r.name == "appliedintelligent.com" && contains(["A", "AAAA", "CNAME"], r.type)
    ]) == 0
    error_message = "global holds no address or CNAME record at the apex; prod routes it to the app tunnel (spec 004 FR-013)."
  }

  assert {
    condition = local.domain_appliedintelligent_com.records_owned_elsewhere == {
      "appliedintelligent.com"             = "prod"
      "staging.appliedintelligent.com"     = "prod"
      "ssh-app.appliedintelligent.com"     = "prod"
      "ssh-workers.appliedintelligent.com" = "prod"
      "grafana.appliedintelligent.com"     = "prod"
      "auth.appliedintelligent.com"        = "prod"
      "auth-admin.appliedintelligent.com"  = "prod"
      "ssh-uat.appliedintelligent.com"     = "uat"
      "ssh-dev.appliedintelligent.com"     = "dev"
      "code.appliedintelligent.com"        = "dev"
      "vscode.appliedintelligent.com"      = "dev"
    }
    error_message = "Exactly the seven prod tunnel hostnames (auth and auth-admin since spec 014), ssh-uat (global's uat tunnel, spec 005 R12) and dev's ssh-dev and code (spec 010 R6) are routed to tunnels outside module.dns (spec 004 FR-014)."
  }
}

# Spec 016 FR-005, research R4: each product's two API names are accepted as prod's tunnel names, on
# top of the zone's fixed list, which is unchanged.
run "product_api_names_are_prod_s" {
  command = plan

  assert {
    condition = local.zone_owned_elsewhere["appliedintelligent.com"] == merge(local.domain_appliedintelligent_com.records_owned_elsewhere, {
      "lumen-api.appliedintelligent.com"         = "prod"
      "lumen-api-staging.appliedintelligent.com" = "prod"
      "*.appliedintelligent.com"                 = "prod"
    })
    error_message = "global accepts exactly lumen-api, lumen-api-staging (spec 016 FR-005) and the wildcard (spec 017 FR-006) as prod's, besides the fixed list."
  }
}

# --- Spec 016 US2: each product's web app projects at their own addresses (FR-003, research R5) ---

run "web_apps_lumen" {
  command = plan

  assert {
    condition     = toset(keys(module.web_apps.projects)) == toset(["lumen", "lumen-staging"])
    error_message = "lumen gets two Pages projects, lumen and lumen-staging (data-model.md Web app project.name)."
  }

  assert {
    condition = alltrue([
      for k, p in module.web_apps.projects : p.hostname == "${k}.appliedintelligent.com"
    ])
    error_message = "Each project's custom domain is its own name under the zone (data-model.md Web app project.custom domain)."
  }

  assert {
    condition = alltrue([
      for k in ["lumen", "lumen-staging"] :
      local.zone_records["appliedintelligent.com"]["cname-${k}"].name == "${k}.appliedintelligent.com" &&
      local.zone_records["appliedintelligent.com"]["cname-${k}"].type == "CNAME" &&
      local.zone_records["appliedintelligent.com"]["cname-${k}"].content == "mock-x1.pages.dev" &&
      local.zone_records["appliedintelligent.com"]["cname-${k}"].proxied == true
    ])
    error_message = "Each web app address is a proxied CNAME to its project's real *.pages.dev name (data-model.md Web app project.DNS record)."
  }

  assert {
    condition = alltrue([
      for k in ["lumen", "lumen-staging"] :
      local.zone_records["appliedintelligent.com"]["cname-${k}"].comment == "managed_by=terra env=prod stack=global role=web-app"
    ])
    error_message = "Each web app record carries the tag marker as its comment, as tunnel records do (constitution X; spec 016 T044)."
  }
}

run "web_apps_two_products" {
  command = plan

  variables {
    products_file = "tests/fixtures/products-two.yaml"
  }

  assert {
    condition     = toset(keys(module.web_apps.projects)) == toset(["lumen", "lumen-staging", "demo", "demo-staging"])
    error_message = "A second entry adds exactly its two projects (SC-005)."
  }

  assert {
    condition     = length(setsubtract(keys(local.zone_records["appliedintelligent.com"]), keys(local.domain_appliedintelligent_com.records))) == 3 + 4
    error_message = "Two products add four web app CNAMEs beside alert mail's three records."
  }

  assert {
    condition = setsubtract(keys(local.zone_owned_elsewhere["appliedintelligent.com"]), keys(local.domain_appliedintelligent_com.records_owned_elsewhere)) == toset([
      "lumen-api.appliedintelligent.com", "lumen-api-staging.appliedintelligent.com",
      "demo-api.appliedintelligent.com", "demo-api-staging.appliedintelligent.com",
      "*.appliedintelligent.com",
    ])
    error_message = "A second entry adds exactly its two API names as prod's, beside the domain's wildcard."
  }
}

run "output_web_apps" {
  command = plan

  assert {
    condition = (
      output.web_apps["lumen"].production.project == "lumen" &&
      output.web_apps["lumen"].production.hostname == "lumen.appliedintelligent.com" &&
      output.web_apps["lumen"].staging.project == "lumen-staging" &&
      output.web_apps["lumen"].staging.hostname == "lumen-staging.appliedintelligent.com" &&
      output.web_apps["lumen"].staging.pages_dev == "mock-x1.pages.dev"
    )
    error_message = "web_apps gives fabrica each product's projects, addresses and *.pages.dev names (research R10)."
  }
}

# Spec 016 US5 scenario 2, FR-011: a product whose names are already taken fails the plan.
run "rejects_product_name_clash" {
  command = plan

  variables {
    products_file = "tests/fixtures/products-clash.yaml"
  }

  expect_failures = [output.web_apps]
}

# --- Spec 005: the permanent uat pieces (research R1, R11, R12; FR-011, FR-013) -------------------
# The tunnel, access and alert-topic modules test their own resources (secret names, the disabled
# alert, the Access policies per route); here global's uat values and wiring are checked.

run "uat_tunnel_routes_only_ssh_behind_access" {
  command = plan

  assert {
    condition = module.uat_tunnel.routes == {
      "ssh-uat" = {
        hostname = "ssh-uat.appliedintelligent.com"
        service  = "ssh://localhost:22"
        access   = "people-and-ci"
      }
    }
    error_message = "The uat tunnel routes exactly ssh-uat to the uat server's SSH, for people and CI (spec 005 FR-011)."
  }

  assert {
    condition     = length(module.uat_tunnel.public_hostnames) == 0 && keys(module.uat_tunnel.access_app_ids) == ["ssh-uat"]
    error_message = "ssh-uat sits behind Access, and the uat tunnel serves nothing public (spec 005 FR-011, FR-012)."
  }
}

run "uat_tunnel_down_alert_is_off" {
  command = plan

  assert {
    condition     = local.uat_tunnel_alert_on_down == false
    error_message = "The permanent uat tunnel is idle between runs, so its down alert is off (spec 005 FR-013)."
  }
}

run "uat_secrets_and_topic_live_in_ai_uat" {
  command = plan

  assert {
    condition = (
      local.uat_vault.vault_id == "ocid1.vault.oc1.eu-frankfurt-1.mock-uat" &&
      local.uat_vault.key_id == "ocid1.key.oc1.eu-frankfurt-1.mock-uat-secrets" &&
      local.uat_vault.compartment_id == "ocid1.compartment.oc1..mock-uat"
    )
    error_message = "The uat tunnel token and the uat-ci token go to uat-vault in ai/uat (spec 005 research R1)."
  }

  assert {
    condition     = output.uat_token_secret_id != null && output.uat_access_secret_id != null && output.uat_tunnel_id == "5d1c2b3a-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    error_message = "global outputs the uat tunnel and the two uat secret ids (ids only)."
  }

  assert {
    condition     = local.uat_tags == { env = "uat", stack = "global" }
    error_message = "The uat pieces are tagged env = uat, stack = global (constitution X)."
  }
}

# --- Spec 008: off-cloud backups --------------------------------------------------------------
# The r2 module tests its own resources; here global's values and wiring are checked.

run "backup_stores_30_and_7_days_prod_locked" {
  command = plan

  assert {
    condition     = output.r2_buckets == { prod = "ai-backups-prod", staging = "ai-backups-staging" }
    error_message = "global creates ai-backups-prod and ai-backups-staging, the names bootstrap's keys are scoped to (spec 008 FR-001)."
  }

  assert {
    condition = (
      module.backups.retention["prod"].expire_days == 30 && module.backups.retention["prod"].lock_days == 30 &&
      module.backups.retention["staging"].expire_days == 7 && module.backups.retention["staging"].lock_days == null
    )
    error_message = "Prod expires and is locked at 30 days; staging expires at 7 with no lock (FR-003, FR-009; Clarifications Q2)."
  }

  assert {
    condition     = output.r2_endpoint == "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com"
    error_message = "r2_endpoint is the account's S3 endpoint (FR-006)."
  }
}

run "no_secret_in_new_outputs" {
  command = plan

  assert {
    condition = !anytrue([
      for v in [jsonencode(output.r2_buckets), output.r2_endpoint] :
      strcontains(lower(v), "secret") || strcontains(lower(v), "token") || strcontains(v, "mock-client")
    ])
    error_message = "No key or token is an output (FR-006, FR-010)."
  }
}

run "r2_usage_threshold_8_gb" {
  command = plan

  assert {
    condition     = output.r2_usage_alert_bytes == 8 * 1024 * 1024 * 1024
    error_message = "The R2 usage check warns at 8 GB (FR-016)."
  }
}

run "rejects_usage_threshold_0" {
  command = plan

  variables {
    r2_usage_alert_gb = 0
  }

  expect_failures = [var.r2_usage_alert_gb]
}

run "rejects_usage_threshold_11" {
  command = plan

  variables {
    r2_usage_alert_gb = 11
  }

  expect_failures = [var.r2_usage_alert_gb]
}

run "rejects_usage_threshold_fraction" {
  command = plan

  variables {
    r2_usage_alert_gb = 8.5
  }

  expect_failures = [var.r2_usage_alert_gb]
}

# Spec 012 US2: the sender's three records are added and no live record changes (FR-005).
run "alert_mail_only_adds_records_under_its_subdomain" {
  command = plan

  assert {
    condition = alltrue([
      for k, r in local.domain_appliedintelligent_com.records :
      jsonencode(local.zone_records["appliedintelligent.com"][k]) == jsonencode(r)
    ])
    error_message = "Every existing record must be passed on exactly as it is (spec 012 FR-005)."
  }

  assert {
    condition = (
      setsubtract(keys(local.zone_records["appliedintelligent.com"]), setunion(keys(local.domain_appliedintelligent_com.records), keys(local.web_app_records))) ==
      toset(["alert-mail-spf", "alert-mail-dkim", "alert-mail-dmarc"])
    )
    error_message = "Alert mail adds exactly its SPF, DKIM and DMARC records (spec 012 FR-003)."
  }

  assert {
    condition = alltrue([
      for r in values(module.alert_mail.dns_records) :
      r.type != "MX" && (r.name == "alerts.appliedintelligent.com" || endswith(r.name, ".alerts.appliedintelligent.com"))
    ])
    error_message = "Alert mail records stay at or under the alerts subdomain, and none receives mail (spec 012 FR-002)."
  }

  assert {
    condition     = module.alert_mail.sender == "monitoring@alerts.appliedintelligent.com"
    error_message = "The one approved sender is monitoring@alerts.appliedintelligent.com (spec 012 FR-001)."
  }
}
