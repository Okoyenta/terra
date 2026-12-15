# Heartbeat invariants on a plan with mocked providers (spec 009 FR-002, FR-004 to FR-006, FR-009;
# data-model.md Heartbeat, Heartbeat secret).

mock_provider "betteruptime" {
  override_during = plan

  mock_resource "betteruptime_heartbeat" {
    defaults = {
      id  = "123456"
      url = "https://uptime.betterstack.com/api/v1/heartbeat/mock-token"
    }
  }
}

mock_provider "oci" {
  override_during = plan

  mock_resource "oci_vault_secret" {
    defaults = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock" }
  }
}

variables {
  name        = "prod alertmanager"
  enabled     = false
  secret_name = "pons-betterstack-heartbeat"
  vault = {
    compartment_id = "ocid1.compartment.oc1..mock-prod"
    vault_id       = "ocid1.vault.oc1.eu-frankfurt-1.mock-prod"
    key_id         = "ocid1.key.oc1.eu-frankfurt-1.mock-prod-secrets"
  }
  tags = { env = "prod", role = "monitoring", stack = "prod" }
}

# --- US1 ----------------------------------------------------------------------------------------

run "timing_and_notifications" {
  command = plan

  assert {
    condition     = betteruptime_heartbeat.this.period == 60
    error_message = "A signal is expected every 60 seconds (FR-002)."
  }

  assert {
    condition     = betteruptime_heartbeat.this.period + betteruptime_heartbeat.this.grace == 300
    error_message = "The owner is alerted after 5 minutes of silence: period + grace = 300 s (FR-002, research R1)."
  }

  assert {
    condition     = betteruptime_heartbeat.this.email == true
    error_message = "The owner is notified by email (FR-003)."
  }

  assert {
    condition = (
      betteruptime_heartbeat.this.sms == false && betteruptime_heartbeat.this.call == false &&
      betteruptime_heartbeat.this.push == false && betteruptime_heartbeat.this.critical_alert == false
    )
    error_message = "Only email: no SMS, call, push or critical alert (research R4)."
  }
}

run "name_carries_severity_runbook_tags" {
  command = plan

  assert {
    condition     = betteruptime_heartbeat.this.name == "CRITICAL monitoring-silent prod alertmanager managed_by=terra env=prod stack=prod role=monitoring"
    error_message = "The name carries the severity, runbook entry and tag marker (FR-006)."
  }
}

run "period_too_short" {
  command = plan

  variables {
    period_seconds = 20
  }

  expect_failures = [var.period_seconds]
}

run "alert_not_after_period" {
  command = plan

  variables {
    alert_after_seconds = 60
  }

  expect_failures = [var.alert_after_seconds]
}

# Spec 013 research R1: Better Stack takes period and grace under a year each; a month is accepted.
run "alert_after_a_year_refused" {
  command = plan

  variables {
    alert_after_seconds = 31536000
  }

  expect_failures = [var.alert_after_seconds]
}

run "monthly_period_accepted" {
  command = plan

  variables {
    period_seconds      = 2678400
    alert_after_seconds = 2851200
  }

  assert {
    condition     = betteruptime_heartbeat.this.period == 2678400
    error_message = "A 31-day period is accepted (spec 013 research R1)."
  }

  assert {
    condition     = betteruptime_heartbeat.this.period + betteruptime_heartbeat.this.grace == 2851200
    error_message = "The restore drill alerts after 33 days of silence (spec 013 FR-002)."
  }
}

# --- US2 and US3 --------------------------------------------------------------------------------

run "paused_when_not_enabled" {
  command = plan

  assert {
    condition     = betteruptime_heartbeat.this.paused == true && output.paused == true
    error_message = "The heartbeat is created paused (FR-004)."
  }
}

run "on_when_enabled" {
  command = plan

  variables {
    enabled = true
  }

  assert {
    condition     = betteruptime_heartbeat.this.paused == false && output.paused == false
    error_message = "enabled = true switches the heartbeat on (FR-005)."
  }

  assert {
    condition = (
      betteruptime_heartbeat.this.period == 60 && betteruptime_heartbeat.this.grace == 240 &&
      betteruptime_heartbeat.this.name == "CRITICAL monitoring-silent prod alertmanager managed_by=terra env=prod stack=prod role=monitoring"
    )
    error_message = "Switching on changes nothing but paused (FR-005)."
  }
}

# --- US4 ----------------------------------------------------------------------------------------

run "address_in_vault_only" {
  command = plan

  assert {
    condition     = oci_vault_secret.this.secret_name == "pons-betterstack-heartbeat"
    error_message = "The address is stored as pons-betterstack-heartbeat (FR-008)."
  }

  assert {
    condition     = oci_vault_secret.this.freeform_tags == tomap({ env = "prod", role = "monitoring", stack = "prod", managed_by = "terra" })
    error_message = "The secret carries env, role, stack and managed_by = terra (constitution X)."
  }

  assert {
    condition     = jsondecode(base64decode(nonsensitive(oci_vault_secret.this.secret_content[0].content))) == { url = "https://uptime.betterstack.com/api/v1/heartbeat/mock-token" }
    error_message = "The secret holds {\"url\"}, the heartbeat's address (FR-008)."
  }

  assert {
    condition     = output.secret_id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock" && output.heartbeat_id == "123456"
    error_message = "The module outputs the secret id and the heartbeat id."
  }

  assert {
    condition     = !strcontains(jsonencode([output.secret_id, output.heartbeat_id, output.paused]), "mock-token")
    error_message = "No output carries the address (FR-009)."
  }
}

run "secret_name_must_be_pons" {
  command = plan

  variables {
    secret_name = "server-heartbeat"
  }

  expect_failures = [var.secret_name]
}

run "tags_need_role" {
  command = plan

  variables {
    tags = { env = "prod", stack = "prod" }
  }

  expect_failures = [var.tags]
}
