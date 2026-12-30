# products module: one entry derives every name; bad entries fail (spec 016 FR-001, FR-004;
# research R3; data-model.md Product entry, Derived names). No providers, no resources.

variables {
  zone_name = "example.com"
  products  = { lumen = {} }
}

run "one_product_derives_everything" {
  command = plan

  assert {
    condition = output.web_apps == {
      "lumen"         = { hostname = "lumen.example.com" }
      "lumen-staging" = { hostname = "lumen-staging.example.com" }
    }
    error_message = "Two web app projects, <p> and <p>-staging, each on its own address (FR-003, FR-004)."
  }

  assert {
    condition = output.api_routes == {
      "lumen-api"         = { service = "http://localhost:80", access = "public" }
      "lumen-api-staging" = { service = "http://localhost:80", access = "public" }
    }
    error_message = "Two public API routes to Caddy on port 80 (FR-002)."
  }

  assert {
    condition     = output.api_hostnames == tolist(["lumen-api-staging.example.com", "lumen-api.example.com"])
    error_message = "api_hostnames lists both API hostnames, sorted (research R4)."
  }

  assert {
    condition = output.api_monitors == {
      "lumen-api.example.com" = { path = "/health", keyword = "\"status\":\"ok\"", runbook_entry = "api-down" }
    }
    error_message = "Only the production API has a monitor, on /health expecting \"status\":\"ok\" (FR-007, FR-017)."
  }

  assert {
    condition     = toset(output.labels) == toset(["lumen", "lumen-staging", "lumen-api", "lumen-api-staging"])
    error_message = "labels lists the four derived labels."
  }

  assert {
    condition     = output.products["lumen"].web.production == "lumen.example.com" && output.products["lumen"].api.staging == "lumen-api-staging.example.com" && output.products["lumen"].project.staging == "lumen-staging"
    error_message = "products gives each product's hostnames and project names."
  }
}

run "api_health_overrides" {
  command = plan

  variables {
    products = { lumen = { api_health = { path = "/healthz", keyword = "ready" } } }
  }

  assert {
    condition     = output.api_monitors["lumen-api.example.com"].path == "/healthz" && output.api_monitors["lumen-api.example.com"].keyword == "ready"
    error_message = "api_health.path and api_health.keyword override the defaults (data-model.md Product entry)."
  }
}

run "api_health_partial_override" {
  command = plan

  variables {
    products = { lumen = { api_health = { path = "/status" } } }
  }

  assert {
    condition     = output.api_monitors["lumen-api.example.com"].path == "/status" && output.api_monitors["lumen-api.example.com"].keyword == "\"status\":\"ok\""
    error_message = "An unset api_health field keeps its default."
  }
}

run "two_products_distinct_labels" {
  command = plan

  variables {
    products = { a1 = {}, b2 = {} }
  }

  assert {
    condition     = length(output.labels) == 8 && length(distinct(output.labels)) == 8
    error_message = "Two products give eight distinct labels."
  }

  assert {
    condition     = length(output.web_apps) == 4 && length(output.api_routes) == 4 && length(output.api_monitors) == 2
    error_message = "Each product adds two projects, two routes and one monitor (SC-005)."
  }
}

run "no_products" {
  command = plan

  variables {
    products = {}
  }

  assert {
    condition     = output.web_apps == {} && output.api_routes == {} && output.api_monitors == {} && output.labels == []
    error_message = "An empty list derives nothing."
  }
}

# --- Bad entries (data-model.md Product entry.key, .api_health.path, .api_health.keyword) ---------

run "rejects_upper_case" {
  command = plan
  variables {
    products = { Lumen = {} }
  }
  expect_failures = [var.products]
}

run "rejects_one_character" {
  command = plan
  variables {
    products = { l = {} }
  }
  expect_failures = [var.products]
}

run "rejects_leading_hyphen" {
  command = plan
  variables {
    products = { "-x" = {} }
  }
  expect_failures = [var.products]
}

run "rejects_trailing_hyphen" {
  command = plan
  variables {
    products = { "x-" = {} }
  }
  expect_failures = [var.products]
}

run "rejects_31_characters" {
  command = plan
  variables {
    products = { "abcdefghijklmnopqrstuvwxyz01234" = {} }
  }
  expect_failures = [var.products]
}

run "rejects_api_ending" {
  command = plan
  variables {
    products = { "x-api" = {} }
  }
  expect_failures = [var.products]
}

run "rejects_staging_ending" {
  command = plan
  variables {
    products = { "x-staging" = {} }
  }
  expect_failures = [var.products]
}

run "rejects_null_entry" {
  command = plan
  variables {
    products = { lumen = null }
  }
  expect_failures = [var.products]
}

run "rejects_misspelt_attribute" {
  command = plan
  variables {
    products = { lumen = { api_helth = { path = "/health" } } }
  }
  expect_failures = [var.products]
}

run "rejects_misspelt_health_field" {
  command = plan
  variables {
    products = { lumen = { api_health = { pth = "/health" } } }
  }
  expect_failures = [var.products]
}

run "rejects_relative_path" {
  command = plan
  variables {
    products = { lumen = { api_health = { path = "health" } } }
  }
  expect_failures = [var.products]
}

run "rejects_empty_keyword" {
  command = plan
  variables {
    products = { lumen = { api_health = { keyword = "" } } }
  }
  expect_failures = [var.products]
}

run "rejects_a_list" {
  command = plan
  variables {
    products = ["lumen"]
  }
  expect_failures = [var.products]
}

# Spec 017 FR-019: names starting with site- are kept for hosted static sites' projects.
run "rejects_site_prefix" {
  command = plan
  variables {
    products = { "site-blog" = {} }
  }
  expect_failures = [var.products]
}

run "allows_names_that_only_resemble_the_prefix" {
  command = plan
  variables {
    products = { sites = {}, siteblog = {} }
  }
  assert {
    condition     = length(output.labels) == 8
    error_message = "Only the exact prefix site- is refused."
  }
}
