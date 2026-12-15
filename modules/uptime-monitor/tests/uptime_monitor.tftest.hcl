# Uptime monitor invariants on a plan with a mocked provider (spec 004 FR-018, FR-019, FR-022;
# spec 014 FR-006, FR-008, FR-009; data-model.md Site monitor).

mock_provider "betteruptime" {}

variables {
  hostnames = {
    "example.com"         = { role = "app" }
    "staging.example.com" = { role = "app" }
    "auth.example.com" = {
      role          = "app"
      path          = "/health/ready"
      keyword       = "\"UP\""
      runbook_entry = "sign-in-down"
    }
  }
  enabled = {}
  tags    = { env = "prod", stack = "prod" }
}

run "one_paused_monitor_per_site" {
  command = plan

  assert {
    condition     = toset(keys(betteruptime_monitor.this)) == toset(["example.com", "staging.example.com", "auth.example.com"])
    error_message = "One outside monitor per public hostname (constitution X, FR-018)."
  }

  assert {
    condition     = alltrue([for m in betteruptime_monitor.this : m.paused == true])
    error_message = "Monitors start paused until their address is served (FR-022; spec 014 FR-008)."
  }

  # A site without its own check settings plans exactly as before spec 014 (spec 014 FR-009).
  assert {
    condition = alltrue([
      for h in ["example.com", "staging.example.com"] :
      betteruptime_monitor.this[h].url == "https://${h}/" &&
      betteruptime_monitor.this[h].monitor_type == "status" &&
      betteruptime_monitor.this[h].required_keyword == null &&
      betteruptime_monitor.this[h].check_frequency == 180 &&
      betteruptime_monitor.this[h].email == true
    ])
    error_message = "Each default monitor checks https://<host>/ for a success status every 3 minutes and emails the team (data-model.md Site monitor)."
  }

  assert {
    condition = (
      betteruptime_monitor.this["example.com"].pronounceable_name ==
      "CRITICAL site-down example.com managed_by=terra env=prod stack=prod role=app"
    )
    error_message = "The monitor name carries severity, runbook entry and the tag marker (FR-019, plan.md gate 10)."
  }
}

run "keyword_monitor" {
  command = plan

  assert {
    condition = (
      betteruptime_monitor.this["auth.example.com"].url == "https://auth.example.com/health/ready" &&
      betteruptime_monitor.this["auth.example.com"].monitor_type == "keyword" &&
      betteruptime_monitor.this["auth.example.com"].required_keyword == "\"UP\"" &&
      betteruptime_monitor.this["auth.example.com"].check_frequency == 180 &&
      betteruptime_monitor.this["auth.example.com"].email == true
    )
    error_message = "A monitor with a keyword checks its own path for that keyword every 3 minutes (spec 014 FR-006, research R3)."
  }

  assert {
    condition = (
      betteruptime_monitor.this["auth.example.com"].pronounceable_name ==
      "CRITICAL sign-in-down auth.example.com managed_by=terra env=prod stack=prod role=app"
    )
    error_message = "A monitor names its own runbook entry (spec 014 FR-010)."
  }
}

run "one_switch_unpauses_one" {
  command = plan

  variables {
    enabled = { "auth.example.com" = true }
  }

  assert {
    condition = { for h, m in betteruptime_monitor.this : h => m.paused } == {
      "example.com"         = true
      "staging.example.com" = true
      "auth.example.com"    = false
    }
    error_message = "Each address is switched on by its own key; the others stay paused (spec 014 FR-008)."
  }
}

run "switch_off_is_paused" {
  command = plan

  variables {
    enabled = { "example.com" = false }
  }

  assert {
    condition     = alltrue([for m in betteruptime_monitor.this : m.paused == true])
    error_message = "A key set to false is the same as a missing key: paused."
  }
}

run "rejects_an_unknown_switch" {
  command = plan
  variables {
    enabled = { "nope.example.com" = true }
  }
  expect_failures = [var.enabled]
}

run "rejects_a_path_without_slash" {
  command = plan
  variables {
    hostnames = { "example.com" = { role = "app", path = "health" } }
  }
  expect_failures = [var.hostnames]
}

run "rejects_a_url_instead_of_a_hostname" {
  command = plan
  variables {
    hostnames = { "https://example.com/" = { role = "app" } }
  }
  expect_failures = [var.hostnames]
}
