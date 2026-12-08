# Global stack invariants on a plan with mocked providers (spec 002 US1). The exactly-one-budget
# check is also the guard that the budget is never removed from code (constitution II).

mock_provider "oci" {}

mock_provider "cloudflare" {
  override_during = plan
}

mock_provider "http" {}

variables {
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
    condition     = length(local.import_records) == 20 && length(local.import_settings) == 2
    error_message = "Every inventoried record but the apex A record (moved to prod, spec 004) and the two settings are imported."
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
    }
    error_message = "Exactly the five prod tunnel hostnames are owned elsewhere (spec 004 FR-014)."
  }
}
