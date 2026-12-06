# Looked up by name unless the caller pins the ids (tests do: Terraform cannot mock this data
# source's nested list attribute).
data "cloudflare_account_api_token_permission_groups_list" "all" {
  count = var.permission_group_ids == null ? 1 : 0

  account_id = var.account_id
  max_items  = 1000
}

locals {
  permission_group_ids = var.permission_group_ids != null ? var.permission_group_ids : {
    for g in data.cloudflare_account_api_token_permission_groups_list.all[0].result : g.name => g.id
  }
}

# Yearly rotation shows up as a replacement in a reviewed plan (FR-029).
resource "time_rotating" "this" {
  rotation_days = var.rotation_days
}

resource "cloudflare_account_token" "this" {
  account_id = var.account_id
  name       = "terra-${var.name}"

  policies = [for p in var.policies : {
    effect            = "allow"
    permission_groups = [for n in p.permission_groups : { id = local.permission_group_ids[n] }]
    # The v5 provider takes resources as a JSON object string.
    resources = jsonencode(p.resources)
  }]

  lifecycle {
    replace_triggered_by = [time_rotating.this]
  }
}

# R2 S3 credentials derive from the token: access key id = token id, secret = SHA-256 of the
# token value (research.md R9, confirmed in the Cloudflare R2 docs).
resource "oci_vault_secret" "r2" {
  count = var.vault_secret == null ? 0 : 1

  compartment_id = var.vault_secret.compartment_id
  vault_id       = var.vault_secret.vault_id
  key_id         = var.vault_secret.key_id
  secret_name    = var.vault_secret.secret_name
  description    = "R2 S3 credentials of token terra-${var.name} for bucket ${var.vault_secret.bucket}; read by pons."

  secret_content {
    content_type = "BASE64"
    content = base64encode(jsonencode({
      access_key_id     = cloudflare_account_token.this.id
      secret_access_key = sha256(cloudflare_account_token.this.value)
      endpoint          = var.vault_secret.endpoint
      bucket            = var.vault_secret.bucket
    }))
  }

  freeform_tags = merge(var.tags, { managed_by = "terra" })
}
