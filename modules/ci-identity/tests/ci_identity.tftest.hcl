mock_provider "oci" {}

mock_provider "time" {}

variables {
  name         = "terraform-ci"
  description  = "Everyday CI identity"
  email        = "owner+terraform-ci@example.com"
  tenancy_ocid = "ocid1.tenancy.oc1..mock"
  api_public_keys = {
    "terraform-ci-202612.pub.pem" = "-----BEGIN PUBLIC KEY-----\nMOCK\n-----END PUBLIC KEY-----"
  }
  policy_statements = ["Allow group GROUP to read buckets in compartment terraform"]
  tags              = { env = "shared", stack = "bootstrap" }
}

run "api_key_identity_has_only_api_keys" {
  command = plan

  assert {
    condition     = oci_identity_user.this.email == "owner+terraform-ci@example.com"
    error_message = "Identity Domains reject users without an email."
  }

  assert {
    condition = (
      oci_identity_user_capabilities_management.this.can_use_api_keys == true &&
      oci_identity_user_capabilities_management.this.can_use_console_password == false &&
      oci_identity_user_capabilities_management.this.can_use_auth_tokens == false &&
      oci_identity_user_capabilities_management.this.can_use_smtp_credentials == false &&
      oci_identity_user_capabilities_management.this.can_use_customer_secret_keys == false
    )
    error_message = "A CI identity may use API keys only (data-model.md Identity.capabilities)."
  }

  assert {
    condition     = length(oci_identity_api_key.this) == 1 && length(oci_identity_customer_secret_key.this) == 0
    error_message = "One API key, no customer secret key expected."
  }

  assert {
    condition     = oci_identity_policy.this[0].statements[0] == "Allow group terraform-ci to read buckets in compartment terraform"
    error_message = "GROUP must be replaced by the identity's own group name."
  }
}

run "storage_identity_writes_key_to_vault" {
  command = plan

  variables {
    name                = "app-storage-prod"
    api_public_keys     = {}
    customer_secret_key = true
    policy_statements   = []
    vault_secret = {
      compartment_id = "ocid1.compartment.oc1..mockprod"
      vault_id       = "ocid1.vault.oc1..mock"
      key_id         = "ocid1.key.oc1..mock"
      secret_name    = "pons-media-prod-s3"
      endpoint       = "https://mockns.compat.objectstorage.mock.oraclecloud.com"
      bucket         = "ai-media-prod"
    }
  }

  assert {
    condition = (
      oci_identity_user_capabilities_management.this.can_use_api_keys == false &&
      oci_identity_user_capabilities_management.this.can_use_customer_secret_keys == true
    )
    error_message = "A storage identity may use customer secret keys only (data-model.md Identity.customer_secret_key)."
  }

  assert {
    condition     = length(oci_vault_secret.s3) == 1 && oci_vault_secret.s3[0].secret_name == "pons-media-prod-s3"
    error_message = "The S3 key must be written to the vault under its pons-* name."
  }

  assert {
    condition     = length(oci_identity_policy.this) == 0
    error_message = "No policy when there are no statements."
  }

  assert {
    condition     = time_rotating.customer_secret_key[0].rotation_days == 365
    error_message = "Customer secret keys rotate yearly (FR-029)."
  }
}

run "rejects_fourth_api_key" {
  command = plan

  variables {
    api_public_keys = {
      a = "-----BEGIN PUBLIC KEY-----\nA\n-----END PUBLIC KEY-----"
      b = "-----BEGIN PUBLIC KEY-----\nB\n-----END PUBLIC KEY-----"
      c = "-----BEGIN PUBLIC KEY-----\nC\n-----END PUBLIC KEY-----"
      d = "-----BEGIN PUBLIC KEY-----\nD\n-----END PUBLIC KEY-----"
    }
  }

  expect_failures = [var.api_public_keys]
}

run "rejects_private_key_material" {
  command = plan

  variables {
    api_public_keys = { bad = "-----BEGIN PRIVATE KEY-----\nX\n-----END PRIVATE KEY-----" }
  }

  expect_failures = [var.api_public_keys]
}

run "replaces_only_the_group_prefix" {
  command = plan

  variables {
    policy_statements = ["Allow group GROUP to use network-security-groups in compartment ai:prod where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'"]
  }

  assert {
    condition     = oci_identity_policy.this[0].statements[0] == "Allow group terraform-ci to use network-security-groups in compartment ai:prod where request.permission = 'NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES'"
    error_message = "Only the leading 'Allow group GROUP' may be replaced; permission names keep their GROUP."
  }
}

run "rejects_statement_for_another_group" {
  command = plan

  variables {
    policy_statements = ["Allow group Administrators to manage all-resources in tenancy"]
  }

  expect_failures = [var.policy_statements]
}

run "rejects_vault_secret_without_key" {
  command = plan

  variables {
    vault_secret = {
      compartment_id = "ocid1.compartment.oc1..mockprod"
      vault_id       = "ocid1.vault.oc1..mock"
      key_id         = "ocid1.key.oc1..mock"
      secret_name    = "pons-media-prod-s3"
      endpoint       = "https://e"
      bucket         = "ai-media-prod"
    }
  }

  expect_failures = [var.vault_secret]
}

# Spec 012: an identity that can only send mail (data-model.md Sending identity, Credential labels).
run "smtp_identity_can_only_send" {
  command = plan

  variables {
    name              = "alert-mail"
    api_public_keys   = {}
    policy_statements = ["Allow group GROUP to use approved-senders in compartment ai:prod"]
    smtp_credentials  = ["1"]
  }

  assert {
    condition     = join(",", output.credential_types) == "smtp"
    error_message = "With labels, SMTP is the only credential type that is on (FR-007)."
  }

  assert {
    condition = (
      join(",", keys(oci_identity_smtp_credential.this)) == "1" &&
      oci_identity_smtp_credential.this["1"].description == "alert-mail 1" &&
      length(oci_identity_api_key.this) == 0 && length(oci_identity_customer_secret_key.this) == 0
    )
    error_message = "One SMTP credential per label and no other key."
  }

  assert {
    condition     = length(oci_vault_secret.smtp) == 0
    error_message = "No secret without smtp_secret."
  }

  assert {
    condition     = [for k in output.keys : "${k.kind} ${k.name}"] == ["oci-smtp-credential alert-mail 1"]
    error_message = "The credential must be in the key inventory."
  }
}

run "smtp_secret_carries_the_last_label" {
  command = plan

  variables {
    name              = "alert-mail"
    api_public_keys   = {}
    policy_statements = []
    smtp_credentials  = ["1", "2"]
    smtp_secret = {
      compartment_id = "ocid1.compartment.oc1..mockprod"
      vault_id       = "ocid1.vault.oc1..mock"
      key_id         = "ocid1.key.oc1..mock"
      secret_name    = "pons-alert-mail-smtp"
      host           = "smtp.email.eu-frankfurt-1.oci.oraclecloud.com"
      port           = 587
      from           = "monitoring@alerts.example.com"
    }
  }

  override_resource {
    override_during = plan
    target          = oci_identity_smtp_credential.this["1"]
    values          = { username = "user-one", password = "made-up-one" }
  }

  override_resource {
    override_during = plan
    target          = oci_identity_smtp_credential.this["2"]
    values          = { username = "user-two", password = "made-up-two" }
  }

  assert {
    condition     = length(oci_identity_smtp_credential.this) == 2
    error_message = "During a routine rotation both credentials work."
  }

  assert {
    condition = nonsensitive(jsondecode(base64decode(oci_vault_secret.smtp[0].secret_content[0].content)) == {
      host     = "smtp.email.eu-frankfurt-1.oci.oraclecloud.com"
      port     = 587
      username = "user-two"
      password = "made-up-two"
      from     = "monitoring@alerts.example.com"
    })
    error_message = "The secret carries the last label's credential with exactly the five fields of the contract."
  }

  assert {
    condition     = issensitive(oci_vault_secret.smtp[0].secret_content[0].content)
    error_message = "The secret's content must be sensitive: the provider does not mark the password (research R6)."
  }
}

run "rejects_three_smtp_labels" {
  command = plan

  variables {
    smtp_credentials = ["1", "2", "3"]
  }

  expect_failures = [var.smtp_credentials]
}

run "rejects_duplicate_smtp_labels" {
  command = plan

  variables {
    smtp_credentials = ["1", "1"]
  }

  expect_failures = [var.smtp_credentials]
}

run "rejects_bad_smtp_label" {
  command = plan

  variables {
    smtp_credentials = ["Second One"]
  }

  expect_failures = [var.smtp_credentials]
}

run "rejects_smtp_secret_without_credential" {
  command = plan

  variables {
    smtp_secret = {
      compartment_id = "ocid1.compartment.oc1..mockprod"
      vault_id       = "ocid1.vault.oc1..mock"
      key_id         = "ocid1.key.oc1..mock"
      secret_name    = "pons-alert-mail-smtp"
      host           = "smtp.example.com"
      port           = 587
      from           = "monitoring@alerts.example.com"
    }
  }

  expect_failures = [var.smtp_secret]
}

# Spec 015: registry identities hold auth tokens only (data-model.md Identities, Token labels, Secrets).
run "auth_token_identity_has_only_auth_tokens" {
  command = plan

  variables {
    name              = "registry-fetch"
    api_public_keys   = {}
    policy_statements = ["Allow group GROUP to read repos in compartment ai:prod"]
    auth_tokens       = ["1"]
  }

  assert {
    condition     = join(",", output.credential_types) == "auth-token"
    error_message = "With labels, auth tokens are the only credential type that is on (spec 015 FR-010)."
  }

  assert {
    condition = (
      join(",", keys(oci_identity_auth_token.this)) == "1" &&
      oci_identity_auth_token.this["1"].description == "registry-fetch 1" &&
      length(oci_identity_api_key.this) == 0 && length(oci_identity_smtp_credential.this) == 0
    )
    error_message = "One auth token per label and no other credential."
  }

  assert {
    condition     = length(oci_vault_secret.auth_token) == 0
    error_message = "No secret without auth_token_secret."
  }

  assert {
    condition     = [for k in output.keys : "${k.kind} ${k.name}"] == ["oci-auth-token registry-fetch 1"]
    error_message = "The token must be in the key inventory with a rotate-by date."
  }
}

run "auth_tokens_off_without_labels" {
  command = plan

  assert {
    condition     = oci_identity_user_capabilities_management.this.can_use_auth_tokens == false && length(oci_identity_auth_token.this) == 0
    error_message = "Auth tokens stay off for every identity without labels (spec 015 FR-010)."
  }
}

run "auth_token_secret_carries_the_last_label" {
  command = plan

  variables {
    name              = "registry-fetch"
    api_public_keys   = {}
    policy_statements = []
    auth_tokens       = ["1", "2"]
    auth_token_secret = {
      compartment_id    = "ocid1.compartment.oc1..mockprod"
      vault_id          = "ocid1.vault.oc1..mock"
      key_id            = "ocid1.key.oc1..mock"
      secret_name       = "pons-registry-fetch"
      registry          = "ocir.eu-frankfurt-1.oci.oraclecloud.com"
      username          = "mockns/registry-fetch"
      repository_prefix = "mockns/fabrica/"
    }
  }

  override_resource {
    override_during = plan
    target          = oci_identity_auth_token.this["1"]
    values          = { token = "made-up-one" }
  }

  override_resource {
    override_during = plan
    target          = oci_identity_auth_token.this["2"]
    values          = { token = "made-up-two" }
  }

  assert {
    condition     = length(oci_identity_auth_token.this) == 2
    error_message = "During a routine rotation both tokens work."
  }

  assert {
    condition = nonsensitive(jsondecode(base64decode(oci_vault_secret.auth_token[0].secret_content[0].content)) == {
      registry          = "ocir.eu-frankfurt-1.oci.oraclecloud.com"
      username          = "mockns/registry-fetch"
      token             = "made-up-two"
      repository_prefix = "mockns/fabrica/"
    })
    error_message = "The secret carries the last label's token with exactly the four fields of data-model.md Secrets."
  }

  assert {
    condition     = issensitive(oci_vault_secret.auth_token[0].secret_content[0].content)
    error_message = "The secret's content must be sensitive (research R6, V5)."
  }
}

run "rejects_three_auth_token_labels" {
  command = plan

  variables {
    auth_tokens = ["1", "2", "3"]
  }

  expect_failures = [var.auth_tokens]
}

run "rejects_duplicate_auth_token_labels" {
  command = plan

  variables {
    auth_tokens = ["1", "1"]
  }

  expect_failures = [var.auth_tokens]
}

run "rejects_bad_auth_token_label" {
  command = plan

  variables {
    auth_tokens = ["Two"]
  }

  expect_failures = [var.auth_tokens]
}

run "rejects_auth_token_secret_without_token" {
  command = plan

  variables {
    auth_token_secret = {
      compartment_id    = "ocid1.compartment.oc1..mockprod"
      vault_id          = "ocid1.vault.oc1..mock"
      key_id            = "ocid1.key.oc1..mock"
      secret_name       = "pons-registry-fetch"
      registry          = "ocir.eu-frankfurt-1.oci.oraclecloud.com"
      username          = "mockns/registry-fetch"
      repository_prefix = "mockns/fabrica/"
    }
  }

  expect_failures = [var.auth_token_secret]
}

run "rejects_auth_token_secret_readable_by_servers" {
  command = plan

  variables {
    auth_tokens = ["1"]
    auth_token_secret = {
      compartment_id    = "ocid1.compartment.oc1..mockprod"
      vault_id          = "ocid1.vault.oc1..mock"
      key_id            = "ocid1.key.oc1..mock"
      secret_name       = "server-registry"
      registry          = "ocir.eu-frankfurt-1.oci.oraclecloud.com"
      username          = "mockns/registry-fetch"
      repository_prefix = "mockns/fabrica/"
    }
  }

  expect_failures = [var.auth_token_secret]
}
