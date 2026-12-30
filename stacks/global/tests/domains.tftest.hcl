# A second domain is one entry in stacks/domains.yaml (spec 017 US3, SC-004): with a made-up second
# domain, global adopts exactly that zone and accepts its wildcard and apex as prod's.

mock_provider "oci" {
  mock_data "oci_kms_vaults" {
    defaults = {
      vaults = [{ id = "ocid1.vault.oc1.eu-frankfurt-1.mock-uat", display_name = "uat-vault", management_endpoint = "https://mock.kms.eu-frankfurt-1.oraclecloud.com" }]
    }
  }

  mock_data "oci_kms_keys" {
    defaults = {
      keys = [{ id = "ocid1.key.oc1.eu-frankfurt-1.mock-uat-secrets", display_name = "uat-secrets-key" }]
    }
  }

  mock_data "oci_identity_compartments" {
    defaults = {
      compartments = [{ id = "ocid1.compartment.oc1..mock", name = "mock" }]
    }
  }
}

mock_provider "cloudflare" {}
mock_provider "random" {}
mock_provider "http" {}

variables {
  tenancy_ocid          = "ocid1.tenancy.oc1..mock"
  region                = "eu-frankfurt-1"
  alert_email           = "owner@example.com"
  cloudflare_account_id = "0123456789abcdef0123456789abcdef"
  cloudflare_read_token = "mock-token"
  domains_file          = "tests/fixtures/domains-two.yaml"
}

override_module {
  target  = module.domains
  outputs = { domain_names = ["appliedintelligent.com", "second.example"] }
}

# Mock providers cannot import or fill the live record list; both zones are overridden instead.
override_data {
  target = module.dns["appliedintelligent.com"].data.cloudflare_dns_records.live[0]
  values = {}
}

override_data {
  target = module.dns["second.example"].data.cloudflare_dns_records.live[0]
  values = {}
}

override_resource {
  override_during = plan
  target          = module.dns["appliedintelligent.com"].cloudflare_zone.this
  values          = { id = "03ae8100378edd2e7c4174de49984350" }
}

override_resource {
  override_during = plan
  target          = module.dns["second.example"].cloudflare_zone.this
  values          = { id = "fedcba9876543210fedcba9876543210" }
}

override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_dns_record.this
}

override_resource {
  target = module.dns["second.example"].cloudflare_dns_record.this
}

override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_zone_setting.this
}

override_resource {
  target = module.dns["second.example"].cloudflare_zone_setting.this
}

run "second_domain_is_adopted_from_its_entry" {
  command = plan

  assert {
    condition     = toset(keys(module.dns)) == toset(["appliedintelligent.com", "second.example"])
    error_message = "Each listed domain is one managed zone (FR-001)."
  }

  assert {
    condition     = output.zone_ids["second.example"] == "fedcba9876543210fedcba9876543210"
    error_message = "The second zone is adopted by the id in its entry (data-model.md Domain entry.zone_id)."
  }

  assert {
    condition = alltrue([
      for d in values(local.domains) : d.settings.always_use_https == "on" && d.settings.min_tls_version == "1.2"
    ])
    error_message = "Every listed domain redirects to HTTPS and needs TLS 1.2 (FR-007)."
  }

  assert {
    condition     = toset(keys(local.zone_records["second.example"])) == toset(["txt-check"])
    error_message = "The second zone holds only its entry's record: no alert mail or web app record of the first."
  }

  assert {
    condition = alltrue([
      contains(keys(local.import_records), "second.example/txt-check"),
      contains(keys(local.import_settings), "second.example/always_use_https"),
      contains(keys(local.import_settings), "second.example/min_tls_version"),
      length(local.import_records) == 7 + 1,
      length(local.import_settings) == 2 + 2,
    ])
    error_message = "The second domain adds exactly its record and two settings to the imports (FR-001)."
  }
}

run "second_domain_routes_are_prod_s" {
  command = plan

  assert {
    condition     = local.zone_owned_elsewhere["second.example"] == { "*.second.example" = "prod", "second.example" = "prod" }
    error_message = "The wildcard and the routed apex are accepted as prod's, and nothing else (FR-006)."
  }

  assert {
    condition     = toset(local.registration_exceptions) == toset(["appliedintelligent.com", "second.example"])
    error_message = "A domain without registration is not checked at Cloudflare Registrar (data-model.md Domain entry.registration)."
  }
}
