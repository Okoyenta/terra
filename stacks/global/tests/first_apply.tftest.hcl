# The first plan of a generated record, when its content is only known after apply. The other suite
# fills generated values during the plan, so it cannot see a record map that becomes unknown as a whole
# and breaks for_each (spec 012, PR 2's first CI plan).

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
  domains_file          = "tests/fixtures/domains-one.yaml"
  tenancy_ocid          = "ocid1.tenancy.oc1..mock"
  region                = "eu-frankfurt-1"
  alert_email           = "owner@example.com"
  cloudflare_account_id = "0123456789abcdef0123456789abcdef"
  cloudflare_read_token = "mock-token"
}

override_module {
  target  = module.domains
  outputs = { domain_names = ["appliedintelligent.com"] }
}

override_data {
  target = module.dns["appliedintelligent.com"].data.cloudflare_dns_records.live[0]
  values = {}
}

override_resource {
  override_during = plan
  target          = module.dns["appliedintelligent.com"].cloudflare_zone.this
  values          = { id = "03ae8100378edd2e7c4174de49984350" }
}

override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_dns_record.this
}

override_resource {
  target = module.dns["appliedintelligent.com"].cloudflare_zone_setting.this
}

run "plans_before_the_signing_key_exists" {
  command = plan

  assert {
    condition     = length(keys(local.zone_records["appliedintelligent.com"])) == length(local.domain_appliedintelligent_com.records) + 3 + 2
    error_message = "The record keys (3 alert mail, 2 web app CNAMEs for lumen) must be known before the generated values are (spec 012 research R3; spec 016: the Pages names are known only after apply)."
  }
}
