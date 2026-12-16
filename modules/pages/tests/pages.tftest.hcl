# pages module invariants on a plan with a mocked provider (spec 008 FR-012, FR-013;
# contracts/r2-and-pages-modules.md modules/pages Guarantees).

mock_provider "cloudflare" {
  override_during = plan
}

variables {
  account_id = "0123456789abcdef0123456789abcdef"
  sites = {
    "site"   = { hostname = "www.example.com" }
    "blog-1" = { hostname = "blog.example.com" }
    "blog-2" = { hostname = "notes.example.com" }
  }
}

# The real *.pages.dev subdomain can carry a suffix when the name is taken (research R6): the
# output must carry the provider's value, never one built from the name.
override_resource {
  target          = cloudflare_pages_project.this["site"]
  override_during = plan
  values          = { subdomain = "site-x1.pages.dev" }
}

run "direct_upload_projects" {
  command = plan

  assert {
    condition     = toset(keys(cloudflare_pages_project.this)) == toset(["site", "blog-1", "blog-2"])
    error_message = "One project per site, named by its key (FR-012)."
  }

  assert {
    condition     = alltrue([for p in cloudflare_pages_project.this : p.source == null && p.production_branch == "main" && p.account_id == var.account_id])
    error_message = "No project has a source block: Direct Upload only, never a dashboard Git connection (FR-013; research R6)."
  }

  # build_config and deployment_configs are optional + computed, so a plan shows them unknown
  # whether set or not; that the module leaves them unset is a code-review guarantee (contract 3).
}

run "one_domain_per_site" {
  command = plan

  assert {
    condition = alltrue([
      for k, s in var.sites : cloudflare_pages_domain.this[k].name == s.hostname && cloudflare_pages_domain.this[k].project_name == k
    ])
    error_message = "Each site's custom domain is attached to its own project (FR-012)."
  }
}

run "outputs_use_the_real_subdomain" {
  command = plan

  assert {
    condition     = output.projects["site"].subdomain == "site-x1.pages.dev" && output.projects["site"].hostname == "www.example.com" && output.projects["site"].name == "site"
    error_message = "projects carries the provider's subdomain, the hostname and the name (contracts r2-and-pages-modules.md)."
  }
}

run "rejects_duplicate_hostnames" {
  command = plan

  variables {
    sites = {
      "site"   = { hostname = "www.example.com" }
      "blog-1" = { hostname = "www.example.com" }
    }
  }

  expect_failures = [var.sites]
}

run "rejects_bad_key" {
  command = plan

  variables {
    sites = { "Site_1" = { hostname = "www.example.com" } }
  }

  expect_failures = [var.sites]
}

# Retiring the last product (spec 016 Edge Cases, T046): an empty map plans zero projects, so the
# removal reaches the allow-destroy guard instead of failing validation.
run "no_sites_plans_nothing" {
  command = plan

  variables {
    sites = {}
  }

  assert {
    condition     = length(cloudflare_pages_project.this) == 0 && length(cloudflare_pages_domain.this) == 0 && output.projects == {}
    error_message = "An empty sites map plans no project and no domain."
  }
}
