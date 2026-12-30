# modules/dns on a plan with a mocked Cloudflare provider (spec 002 US2, T027).
# prevent_destroy on the zone is checked by review: a plan test cannot exercise it.

mock_provider "cloudflare" {
  override_during = plan

  mock_resource "cloudflare_zone" {
    defaults = {
      id           = "0123456789abcdef0123456789abcdef"
      name_servers = ["a.ns.cloudflare.com", "b.ns.cloudflare.com"]
    }
  }
}

variables {
  account_id = "fedcba9876543210fedcba9876543210"
  zone_name  = "example.com"
  settings   = { always_use_https = "off", min_tls_version = "1.0" }
  records = {
    "a-root" = { name = "example.com", type = "A", content = "192.0.2.1", ttl = 1, proxied = false }
    "mx-1"   = { name = "example.com", type = "MX", content = "mx.example.net", ttl = 1, priority = 10 }
  }
  # What the live zone holds (Terraform cannot mock the cloudflare_dns_records nested list).
  live_record_keys = ["A example.com 192.0.2.1", "MX example.com mx.example.net"]
}

run "zone_records_and_two_settings_are_planned" {
  command = plan

  assert {
    condition     = cloudflare_zone.this.name == "example.com" && cloudflare_zone.this.type == "full"
    error_message = "One zone is planned with its name and type."
  }

  assert {
    condition     = toset(keys(cloudflare_dns_record.this)) == toset(["a-root", "mx-1"])
    error_message = "Records are keyed as given."
  }

  assert {
    condition     = cloudflare_dns_record.this["mx-1"].priority == 10 && cloudflare_dns_record.this["a-root"].proxied == false
    error_message = "Record attributes are passed exactly."
  }

  assert {
    condition     = toset(keys(cloudflare_zone_setting.this)) == toset(["always_use_https", "min_tls_version"])
    error_message = "Exactly two zone settings are managed (FR-011)."
  }
}

run "unmanaged_live_record_fails" {
  command = plan

  variables {
    records = {
      "a-root" = { name = "example.com", type = "A", content = "192.0.2.1", ttl = 1, proxied = false }
    }
  }

  expect_failures = [output.record_ids]
}

run "excepted_live_record_passes" {
  command = plan

  variables {
    records = {
      "a-root" = { name = "example.com", type = "A", content = "192.0.2.1", ttl = 1, proxied = false }
    }
    unmanaged_record_exceptions = ["MX example.com mx.example.net"]
  }
}

run "rejects_bad_ttl" {
  command = plan

  variables {
    records = {
      "a-root" = { name = "example.com", type = "A", content = "192.0.2.1", ttl = 10 }
    }
  }

  expect_failures = [var.records]
}

run "rejects_mx_without_priority" {
  command = plan

  variables {
    records = {
      "mx-1" = { name = "example.com", type = "MX", content = "mx.example.net", ttl = 1 }
    }
  }

  expect_failures = [var.records]
}

run "rejects_bad_setting_value" {
  command = plan

  variables {
    settings = { always_use_https = "on", min_tls_version = "1.4" }
  }

  expect_failures = [var.settings]
}

# Hostnames owned by another stack (spec 004 R6, FR-014): only a tunnel CNAME at an owned name is
# accepted; anything else at that name, or a tunnel CNAME elsewhere, still fails the guard.
run "tunnel_cname_at_owned_name_passes" {
  command = plan

  variables {
    records_owned_elsewhere = { "ssh-app.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME ssh-app.example.com 0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com",
    ]
  }
}

run "a_record_at_owned_name_fails" {
  command = plan

  variables {
    records_owned_elsewhere = { "ssh-app.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "A ssh-app.example.com 192.0.2.7",
    ]
  }

  expect_failures = [output.record_ids]
}

run "other_cname_at_owned_name_fails" {
  command = plan

  variables {
    records_owned_elsewhere = { "ssh-app.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME ssh-app.example.com attacker.example.net",
    ]
  }

  expect_failures = [output.record_ids]
}

run "tunnel_cname_at_unowned_name_fails" {
  command = plan

  variables {
    records_owned_elsewhere = { "ssh-app.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME grafana.example.com 0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com",
    ]
  }

  expect_failures = [output.record_ids]
}

run "rejects_owned_name_outside_the_zone" {
  command = plan

  variables {
    records_owned_elsewhere = { "ssh-app.example.org" = "prod" }
  }

  expect_failures = [var.records_owned_elsewhere]
}

run "rejects_unknown_owning_stack" {
  command = plan

  variables {
    records_owned_elsewhere = { "ssh-app.example.com" = "global" }
  }

  expect_failures = [var.records_owned_elsewhere]
}

# Spec 017 FR-006, research R5: a domain's wildcard is accepted like any other prod name, only as a
# tunnel CNAME and only when listed.
run "tunnel_wildcard_at_owned_name_passes" {
  command = plan

  variables {
    records_owned_elsewhere = { "*.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME *.example.com 0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com",
    ]
  }
}

run "wildcard_to_another_target_fails" {
  command = plan

  variables {
    records_owned_elsewhere = { "*.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME *.example.com attacker.example.net",
    ]
  }

  expect_failures = [output.record_ids]
}

run "unlisted_wildcard_fails" {
  command = plan

  variables {
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME *.example.com 0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com",
    ]
  }

  expect_failures = [output.record_ids]
}

# An owned wildcard accepts the wildcard record itself, not every name under it.
run "owned_wildcard_does_not_cover_other_names" {
  command = plan

  variables {
    records_owned_elsewhere = { "*.example.com" = "prod" }
    live_record_keys = [
      "A example.com 192.0.2.1",
      "MX example.com mx.example.net",
      "CNAME stray.example.com 0b4c3c1e-7a1d-4c3e-9f55-2f1f9c1d2e3f.cfargotunnel.com",
    ]
  }

  expect_failures = [output.record_ids]
}
