locals {
  tags = merge(var.tags, { managed_by = "terra" })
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
  can_use_auth_tokens          = false
  can_use_console_password     = false
  can_use_smtp_credentials     = false
}

resource "oci_identity_api_key" "this" {
  for_each = var.api_public_keys

  user_id   = oci_identity_user.this.id
  key_value = trimspace(each.value)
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
