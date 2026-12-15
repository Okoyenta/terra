locals {
  tags = merge(var.tags, { managed_by = "terra" })

  # The last label is the one readers get (spec 012 data-model.md Credential labels.delivered).
  smtp_delivered = try(var.smtp_credentials[length(var.smtp_credentials) - 1], null)

  # Likewise for auth tokens (spec 015 data-model.md Token labels.delivered).
  auth_token_delivered = try(var.auth_tokens[length(var.auth_tokens) - 1], null)
}

resource "oci_identity_user" "this" {
  compartment_id = var.tenancy_ocid
  name           = var.name
  description    = var.description
  email          = var.email

  freeform_tags = local.tags
}

resource "oci_identity_group" "this" {
  compartment_id = var.tenancy_ocid
  name           = var.name
  description    = var.description

  freeform_tags = local.tags
}

resource "oci_identity_user_group_membership" "this" {
  user_id  = oci_identity_user.this.id
  group_id = oci_identity_group.this.id
}

# Only the one credential type the identity uses (data-model.md Identity.capabilities).
resource "oci_identity_user_capabilities_management" "this" {
  user_id                      = oci_identity_user.this.id
  can_use_api_keys             = length(var.api_public_keys) > 0
  can_use_customer_secret_keys = var.customer_secret_key
  can_use_auth_tokens          = length(var.auth_tokens) > 0
  can_use_console_password     = false
  can_use_smtp_credentials     = length(var.smtp_credentials) > 0
}

resource "oci_identity_api_key" "this" {
  for_each = var.api_public_keys

  user_id   = oci_identity_user.this.id
  key_value = trimspace(each.value)

  # Oracle refuses a key while API keys are off for the user: a user's first key must wait for the
  # capability change (#95's apply failed without this).
  depends_on = [oci_identity_user_capabilities_management.this]
}

# Yearly rotation shows up as a replacement in a reviewed plan (FR-029).
resource "time_rotating" "customer_secret_key" {
  count = var.customer_secret_key ? 1 : 0

  rotation_days = var.rotation_days
}

resource "oci_identity_customer_secret_key" "this" {
  count = var.customer_secret_key ? 1 : 0

  user_id      = oci_identity_user.this.id
  display_name = "${var.name}-s3"

  lifecycle {
    replace_triggered_by = [time_rotating.customer_secret_key[0]]
  }
}

resource "oci_vault_secret" "s3" {
  count = var.vault_secret == null ? 0 : 1

  compartment_id = var.vault_secret.compartment_id
  vault_id       = var.vault_secret.vault_id
  key_id         = var.vault_secret.key_id
  secret_name    = var.vault_secret.secret_name
  description    = "S3-compatible key of ${var.name} for bucket ${var.vault_secret.bucket}; read by pons."

  secret_content {
    content_type = "BASE64"
    content = base64encode(jsonencode({
      access_key_id     = oci_identity_customer_secret_key.this[0].id
      secret_access_key = oci_identity_customer_secret_key.this[0].key
      endpoint          = var.vault_secret.endpoint
      bucket            = var.vault_secret.bucket
    }))
  }

  freeform_tags = local.tags
}

# Mail credentials, one per label (spec 012). Routine rotation adds a label and later removes the old one,
# so there is no moment without a working credential; that is why they do not rotate by time.
# The provider does not mark `password` as sensitive: a plan that removes a credential prints it, and
# plan.yml and apply.yml hide it (research R6). Never put it in an output.
resource "oci_identity_smtp_credential" "this" {
  for_each = toset(var.smtp_credentials)

  user_id     = oci_identity_user.this.id
  description = "${var.name} ${each.key}"

  # OCI refuses a credential type the user may not use yet.
  depends_on = [oci_identity_user_capabilities_management.this]
}

resource "oci_vault_secret" "smtp" {
  count = var.smtp_secret == null ? 0 : 1

  compartment_id = var.smtp_secret.compartment_id
  vault_id       = var.smtp_secret.vault_id
  key_id         = var.smtp_secret.key_id
  secret_name    = var.smtp_secret.secret_name
  description    = "Mail credential of ${var.name} for ${var.smtp_secret.from}; read by pons."

  secret_content {
    content_type = "BASE64"
    content = sensitive(base64encode(jsonencode({
      host     = var.smtp_secret.host
      port     = var.smtp_secret.port
      username = oci_identity_smtp_credential.this[local.smtp_delivered].username
      password = oci_identity_smtp_credential.this[local.smtp_delivered].password
      from     = var.smtp_secret.from
    })))
  }

  freeform_tags = local.tags
}

# Registry auth tokens, one per label (spec 015 research R3, R7). Rotation works like the mail
# credentials: add a label, let fabrica or pons pick up the new token, then remove the old label. Never
# put the token in an output; plan logs are redacted by scripts/plan-comment.sh either way (research V5).
resource "oci_identity_auth_token" "this" {
  for_each = toset(var.auth_tokens)

  user_id     = oci_identity_user.this.id
  description = "${var.name} ${each.key}"

  # OCI refuses a credential type the user may not use yet.
  depends_on = [oci_identity_user_capabilities_management.this]
}

resource "oci_vault_secret" "auth_token" {
  count = var.auth_token_secret == null ? 0 : 1

  compartment_id = var.auth_token_secret.compartment_id
  vault_id       = var.auth_token_secret.vault_id
  key_id         = var.auth_token_secret.key_id
  secret_name    = var.auth_token_secret.secret_name
  description    = "Registry login of ${var.name} for ${var.auth_token_secret.repository_prefix}* (spec 015)."

  secret_content {
    content_type = "BASE64"
    content = sensitive(base64encode(jsonencode({
      registry          = var.auth_token_secret.registry
      username          = var.auth_token_secret.username
      token             = oci_identity_auth_token.this[local.auth_token_delivered].token
      repository_prefix = var.auth_token_secret.repository_prefix
    })))
  }

  freeform_tags = local.tags
}

resource "oci_identity_policy" "this" {
  count = length(var.policy_statements) > 0 ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${var.name}-policy"
  description    = "Rights of ${var.name}; changed only through bootstrap."
  # Only the validated prefix is replaced: permission names such as
  # NETWORK_SECURITY_GROUP_LIST_SECURITY_RULES contain GROUP too.
  statements = [for s in var.policy_statements : replace(s, "/^Allow group GROUP /", "Allow group ${var.name} ")]

  freeform_tags = local.tags
}
