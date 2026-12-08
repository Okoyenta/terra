# Uptime monitor invariants on a plan with a mocked provider (spec 004 FR-018, FR-019, FR-022;
# data-model.md Site monitor).

mock_provider "betteruptime" {}

variables {
  hostnames = {
    "example.com"         = "app"
    "staging.example.com" = "app"
  }
  enabled = false
  tags    = { env = "prod", stack = "prod" }
}

run "one_paused_monitor_per_site" {
  command = plan

  assert {
    condition     = toset(keys(betteruptime_monitor.this)) == toset(["example.com", "staging.example.com"])
    error_message = "One outside monitor per public hostname (constitution X, FR-018)."
  }

  assert {
    condition     = alltrue([for m in betteruptime_monitor.this : m.paused == true])
    error_message = "Monitors start paused until the sites are served (FR-022)."
  }

  assert {
    condition = alltrue([
      for h, m in betteruptime_monitor.this :
      m.url == "https://${h}/" && m.monitor_type == "status" && m.check_frequency == 180 && m.email == true
    ])
    error_message = "Each monitor checks https://<host>/ every 3 minutes and emails the team (data-model.md Site monitor)."
  }

  assert {
    condition = (
      betteruptime_monitor.this["example.com"].pronounceable_name ==
      "CRITICAL site-down example.com managed_by=terra env=prod stack=prod role=app"
    )
    error_message = "The monitor name carries severity, runbook entry and the tag marker (FR-019, plan.md gate 10)."
  }
}

run "enabled_unpauses" {
  command = plan

  variables {
    enabled = true
  }

  assert {
    condition     = alltrue([for m in betteruptime_monitor.this : m.paused == false])
    error_message = "Setting enabled turns every monitor on (FR-022)."
  }
}

run "rejects_a_url_instead_of_a_hostname" {
  command = plan
  variables {
    hostnames = { "https://example.com/" = "app" }
  }
  expect_failures = [var.hostnames]
}
