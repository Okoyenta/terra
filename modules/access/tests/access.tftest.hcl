# Access module invariants on a plan with mocked providers (spec 004 FR-012, FR-015; contracts/modules.md
# `modules/access`).

mock_provider "cloudflare" {
  override_during = plan
}

mock_provider "oci" {
  override_during = plan
}

override_resource {
  target          = cloudflare_zero_trust_access_service_token.ci
  override_during = plan
  values = {
    id            = "service-token-mock"
    client_id     = "mock-client-id.access"
    client_secret = "mock-client-secret-value"
  }
}

override_resource {
  target          = oci_vault_secret.ci
  override_during = plan
  values          = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock-access-ci" }
}

override_resource {
  target          = cloudflare_zero_trust_access_policy.this
  override_during = plan
  values          = { id = "policy-mock" }
}

variables {
  env         = "prod"
  account_id  = "0123456789abcdef0123456789abcdef"
  owner_email = "owner@example.com"
  vault = {
    compartment_id = "ocid1.compartment.oc1..mock-prod"
    vault_id       = "ocid1.vault.oc1.eu-frankfurt-1.mock"
    key_id         = "ocid1.key.oc1.eu-frankfurt-1.mock"
  }
  tags = { env = "prod", stack = "prod" }
}

run "people_and_ci_policies" {
  command = plan

  assert {
    condition = (
      cloudflare_zero_trust_access_policy.this["people"].name == "prod-people" &&
      cloudflare_zero_trust_access_policy.this["people"].decision == "allow" &&
      length(cloudflare_zero_trust_access_policy.this["people"].include) == 1 &&
      nonsensitive(tolist(cloudflare_zero_trust_access_policy.this["people"].include)[0].email.email) == "owner@example.com" &&
      nonsensitive(tolist(cloudflare_zero_trust_access_policy.this["people"].include)[0].service_token) == null
    )
    error_message = "The people policy admits only the owner's email (FR-012)."
  }

  assert {
    condition = (
      cloudflare_zero_trust_access_policy.this["ci"].name == "prod-ci" &&
      cloudflare_zero_trust_access_policy.this["ci"].decision == "non_identity" &&
      length(cloudflare_zero_trust_access_policy.this["ci"].include) == 1 &&
      tolist(cloudflare_zero_trust_access_policy.this["ci"].include)[0].service_token.token_id == "service-token-mock" &&
      tolist(cloudflare_zero_trust_access_policy.this["ci"].include)[0].email == null
    )
    error_message = "The CI policy is non_identity and admits only the CI service token (FR-012)."
  }

  assert {
    condition     = cloudflare_zero_trust_access_service_token.ci.name == "prod-ci" && cloudflare_zero_trust_access_service_token.ci.duration == "8760h"
    error_message = "One CI service token, prod-ci, valid for a year (data-model.md Access)."
  }
}

run "client_secret_only_in_the_vault" {
  command = plan

  assert {
    condition     = oci_vault_secret.ci.secret_name == "pons-access-ci" && issensitive(oci_vault_secret.ci.secret_content[0].content)
    error_message = "The service token is stored as pons-access-ci, with sensitive content (FR-015)."
  }

  assert {
    condition = nonsensitive(
      jsondecode(base64decode(oci_vault_secret.ci.secret_content[0].content)) ==
      { client_id = "mock-client-id.access", client_secret = "mock-client-secret-value" }
    )
    error_message = "The vault secret holds client_id and client_secret (contracts/vault-secrets.md)."
  }

  assert {
    condition     = !strcontains(jsonencode([output.policy_ids, output.ci_client_id, output.ci_secret_id]), "mock-client-secret-value")
    error_message = "No output may carry the client secret (FR-015)."
  }
}

run "token_expiry_alert" {
  command = plan

  assert {
    condition = (
      cloudflare_notification_policy.token_expiry.alert_type == "expiring_service_token_alert" &&
      strcontains(cloudflare_notification_policy.token_expiry.name, "WARNING") &&
      strcontains(cloudflare_notification_policy.token_expiry.name, "access-token-rotate") &&
      strcontains(cloudflare_notification_policy.token_expiry.description, "managed_by=terra env=prod stack=prod")
    )
    error_message = "An expiring CI token warns the owner, naming severity, runbook and the tag marker (constitution X)."
  }
}

run "rejects_bad_duration" {
  command = plan
  variables {
    service_token_duration = "1y"
  }
  expect_failures = [var.service_token_duration]
}
