# The domains list's rules and derived values (spec 017 FR-001, FR-009; data-model.md Domain entry).
# No providers: the module holds no resources.

variables {
  domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef" } }
}

run "one_entry_gets_the_defaults" {
  command = plan

  assert {
    condition     = output.domains["example.com"].apex == false && output.domains["example.com"].retired == false
    error_message = "apex and retired must default to false."
  }

  assert {
    condition     = length(output.domains["example.com"].records) == 0 && output.domains["example.com"].registration == null
    error_message = "records must default to none and registration to null."
  }

  assert {
    condition     = output.wildcards == { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", apex = false } }
    error_message = "A listed domain gets a wildcard, without its apex."
  }

  assert {
    condition     = output.accepted_names == { "example.com" = ["*.example.com"] }
    error_message = "Only the wildcard is accepted when the apex is not routed."
  }
}

run "apex_is_accepted_when_routed" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", apex = true } }
  }

  assert {
    condition     = output.wildcards["example.com"].apex && toset(output.accepted_names["example.com"]) == toset(["*.example.com", "example.com"])
    error_message = "apex = true routes the domain itself and accepts its record."
  }
}

run "retired_keeps_the_zone_without_routes" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", retired = true } }
  }

  assert {
    condition     = length(output.wildcards) == 0
    error_message = "A retired domain must have no route."
  }

  assert {
    condition     = output.zone_ids == tolist(["0123456789abcdef0123456789abcdef"]) && contains(keys(output.domains), "example.com") && output.accepted_names["example.com"] == ["*.example.com"]
    error_message = "A retired domain stays managed, and its wildcard stays accepted until prod has removed it."
  }
}

run "two_domains_sorted" {
  command = plan

  variables {
    domains = {
      "a.example" = { zone_id = "ffffffffffffffffffffffffffffffff" }
      "b.example" = {
        zone_id      = "0123456789abcdef0123456789abcdef"
        records      = { mx = { id = "fedcba9876543210fedcba9876543210", name = "b.example", type = "MX", content = "mail.example", ttl = 1, priority = 10 } }
        registration = { auto_renew = true, locked = true, privacy_mode = "redaction" }
      }
    }
  }

  assert {
    condition     = output.zone_ids == tolist(["0123456789abcdef0123456789abcdef", "ffffffffffffffffffffffffffffffff"])
    error_message = "zone_ids must be sorted and hold every zone."
  }

  assert {
    condition     = output.domains["b.example"].records.mx.content == "mail.example" && output.domains["b.example"].registration.locked
    error_message = "records and registration must pass through."
  }
}

run "rejects_an_empty_list" {
  command = plan

  variables {
    domains = {}
  }

  expect_failures = [var.domains]
}

run "rejects_an_upper_case_domain" {
  command = plan

  variables {
    domains = { "Example.com" = { zone_id = "0123456789abcdef0123456789abcdef" } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_bare_label" {
  command = plan

  variables {
    domains = { "example" = { zone_id = "0123456789abcdef0123456789abcdef" } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_missing_zone_id" {
  command = plan

  variables {
    domains = { "example.com" = { apex = true } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_malformed_zone_id" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123" } }
  }

  expect_failures = [var.domains]
}

# An unquoted all-digit id reads as a number in YAML and loses digits.
run "rejects_a_zone_id_read_as_a_number" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = 12345678901234567890123456789012 } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_repeated_zone_id" {
  command = plan

  variables {
    domains = {
      "a.example" = { zone_id = "0123456789abcdef0123456789abcdef" }
      "b.example" = { zone_id = "0123456789abcdef0123456789abcdef" }
    }
  }

  expect_failures = [var.domains]
}

run "rejects_an_unknown_attribute" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", apexx = true } }
  }

  expect_failures = [var.domains]
}

run "rejects_an_empty_entry" {
  command = plan

  variables {
    domains = { "example.com" = null }
  }

  expect_failures = [var.domains]
}

run "rejects_a_non_boolean_apex" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", apex = "yes" } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_non_boolean_retired" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", retired = "true" } }
  }

  expect_failures = [var.domains]
}

run "rejects_an_unknown_registration_attribute" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", registration = { auto_renew = true, locked = true, privacy = "off" } } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_record_without_id" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", records = { a = { name = "www.example.com", type = "A", content = "192.0.2.1", ttl = 1 } } } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_misspelt_record_attribute" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", records = { a = { id = "fedcba9876543210fedcba9876543210", name = "www.example.com", type = "A", content = "192.0.2.1", ttl = 1, proxed = true } } } }
  }

  expect_failures = [var.domains]
}

run "rejects_an_apex_that_holds_an_address_record" {
  command = plan

  variables {
    domains = { "example.com" = { zone_id = "0123456789abcdef0123456789abcdef", apex = true, records = { a = { id = "fedcba9876543210fedcba9876543210", name = "example.com", type = "A", content = "192.0.2.1", ttl = 1 } } } }
  }

  expect_failures = [var.domains]
}

run "rejects_a_list" {
  command = plan

  variables {
    domains = ["example.com"]
  }

  expect_failures = [var.domains]
}
