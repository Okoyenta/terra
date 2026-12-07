mock_provider "oci" {}

mock_provider "time" {}

mock_provider "cloudflare" {}

variables {
  # Terraform cannot mock the permission-group list (nested list); pin the ids instead.
  permission_group_ids = {
    "Workers R2 Storage Bucket Item Write" = "11111111111111111111111111111111"
    "Pages Write"                          = "22222222222222222222222222222222"
  }
  name       = "r2-backup-prod"
  account_id = "0123456789abcdef0123456789abcdef"
  policies = [{
    permission_groups = ["Workers R2 Storage Bucket Item Write"]
    resources         = { "com.cloudflare.edge.r2.bucket.0123456789abcdef0123456789abcdef_default_ai-backups-prod" = "*" }
  }]
  vault_secret = {
    compartment_id = "ocid1.compartment.oc1..mockprod"
    vault_id       = "ocid1.vault.oc1..mock"
    key_id         = "ocid1.key.oc1..mock"
    secret_name    = "pons-r2-backup-prod"
    endpoint       = "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com"
    bucket         = "ai-backups-prod"
  }
  tags = { env = "prod", stack = "bootstrap" }
}

run "r2_token_is_bucket_scoped_and_written_to_vault" {
  command = plan

  assert {
    condition     = cloudflare_account_token.this.policies[0].permission_groups[0].id == "11111111111111111111111111111111"
    error_message = "Permission groups must be resolved by name (data-model.md Cloudflare token.policies)."
  }

  assert {
    condition     = length(jsondecode(cloudflare_account_token.this.policies[0].resources)) == 1
    error_message = "An R2 backup token covers exactly one bucket."
  }

  assert {
    condition     = length(oci_vault_secret.r2) == 1 && oci_vault_secret.r2[0].secret_name == "pons-r2-backup-prod"
    error_message = "R2 credentials go to the prod vault under their pons-* name (data-model.md Cloudflare token.delivery)."
  }

  assert {
    condition     = time_rotating.this.rotation_days == 365
    error_message = "Issued tokens rotate yearly (data-model.md Cloudflare token.rotation)."
  }
}

run "rejects_rotation_longer_than_a_year" {
  command = plan

  variables {
    rotation_days = 400
  }

  expect_failures = [var.rotation_days]
}

run "output_token_without_vault" {
  command = plan

  variables {
    name         = "pages-deploy"
    vault_secret = null
    policies = [{
      permission_groups = ["Pages Write"]
      resources         = { "com.cloudflare.api.account.0123456789abcdef0123456789abcdef" = "*" }
    }]
  }

  assert {
    condition     = length(oci_vault_secret.r2) == 0
    error_message = "The deploy token is delivered as a sensitive output, not a vault secret."
  }
}

run "rejects_user_wide_scope" {
  command = plan

  variables {
    policies = [{
      permission_groups = ["Pages Write"]
      resources         = { "com.cloudflare.api.user.*" = "*" }
    }]
  }

  expect_failures = [var.policies]
}

run "all_zones_nests_under_the_account" {
  command = plan

  variables {
    name = "global-plan"
    permission_group_ids = {
      "Zone Read" = "33333333333333333333333333333333"
    }
    policies = [{
      permission_groups = ["Zone Read"]
      all_zones         = true
    }]
    vault_secret = null
  }

  assert {
    # Cloudflare rejects a bare zone.* on an account-owned token (error 1001).
    condition = jsondecode(cloudflare_account_token.this.policies[0].resources) == {
      "com.cloudflare.api.account.0123456789abcdef0123456789abcdef" = { "com.cloudflare.api.account.zone.*" = "*" }
    }
    error_message = "all_zones must nest zone.* under the token's account."
  }
}

run "rejects_all_zones_with_resources" {
  command = plan

  variables {
    name = "global-plan"
    policies = [{
      permission_groups = ["Pages Write"]
      resources         = { "com.cloudflare.api.account.0123456789abcdef0123456789abcdef" = "*" }
      all_zones         = true
    }]
    vault_secret = null
  }

  expect_failures = [var.policies]
}
