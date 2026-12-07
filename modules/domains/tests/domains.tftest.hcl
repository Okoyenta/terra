# modules/domains on a plan with mocked Cloudflare and http providers (spec 002 US2, T028).

mock_provider "cloudflare" {}

mock_provider "http" {
  mock_data "http" {
    defaults = {
      status_code   = 200
      response_body = "{\"success\":true,\"result\":{\"status\":\"active\",\"auto_renew\":true,\"locked\":true,\"privacy_mode\":\"redaction\"}}"
    }
  }
}

variables {
  account_id            = "fedcba9876543210fedcba9876543210"
  cloudflare_read_token = "mock-token"
  # What the account holds (Terraform cannot mock the cloudflare_zones nested list).
  live_zone_names = ["example.com"]
  domains = {
    "example.com" = { registration = { auto_renew = true, locked = true, privacy_mode = "redaction" } }
  }
}

run "matching_registration_passes" {
  command = plan

  assert {
    condition     = output.domain_names == tolist(["example.com"])
    error_message = "domain_names lists the managed domains."
  }
}

run "unmanaged_zone_fails" {
  command = plan

  variables {
    domains = {
      "other.com" = { registration = { auto_renew = true, locked = true, privacy_mode = "redaction" } }
    }
  }

  expect_failures = [output.domain_names]
}

run "registration_mismatch_fails" {
  command = plan

  variables {
    domains = {
      "example.com" = { registration = { auto_renew = false, locked = true, privacy_mode = "redaction" } }
    }
  }

  expect_failures = [data.http.registration]
}

run "failed_lookup_fails" {
  command = plan

  override_data {
    target = data.http.registration["example.com"]
    values = {
      status_code   = 404
      response_body = "{\"success\":false,\"result\":null}"
    }
  }

  expect_failures = [data.http.registration]
}

run "excepted_domain_is_not_checked" {
  command = plan

  variables {
    domains = {
      "example.com" = {}
    }
    registration_exceptions = ["example.com"]
  }

  override_data {
    target = data.http.registration["example.com"]
    values = {
      status_code   = 404
      response_body = "{}"
    }
  }
}

run "rejects_missing_registration_without_exception" {
  command = plan

  variables {
    domains = {
      "example.com" = {}
    }
  }

  expect_failures = [var.domains]
}
