# Looked up by name unless the caller pins the ids (tests do: Terraform cannot mock this data
# source's nested list attribute).
data "cloudflare_account_api_token_permission_groups_list" "all" {
  count = var.permission_group_ids == null ? 1 : 0

  account_id = var.account_id
  max_items  = 1000
}

locals {
  # Some names exist at two levels (account and zone, e.g. "Access: Apps and Policies Write"), so
  # groups are grouped by name and each policy picks the one whose scope matches its resources.
  groups_by_name = var.permission_group_ids != null ? {} : {
    for g in data.cloudflare_account_api_token_permission_groups_list.all[0].result : g.name => g...
  }

  policy_scopes = [for p in var.policies : (
    p.all_zones ? "com.cloudflare.api.account.zone" :
    anytrue([for k in keys(p.resources) : startswith(k, "com.cloudflare.api.account.zone.")]) ? "com.cloudflare.api.account.zone" :
    anytrue([for k in keys(p.resources) : startswith(k, "com.cloudflare.edge.r2.bucket.")]) ? "com.cloudflare.edge.r2.bucket" :
    "com.cloudflare.api.account"
  )]

  policy_group_ids = [for i, p in var.policies : [for n in p.permission_groups : (
    var.permission_group_ids != null ? var.permission_group_ids[n] :
    length(local.groups_by_name[n]) == 1 ? local.groups_by_name[n][0].id :
    one([for g in local.groups_by_name[n] : g.id if contains(g.scopes, local.policy_scopes[i])])
  )]]
}

# Yearly rotation shows up as a replacement in a reviewed plan (FR-029).
resource "time_rotating" "this" {
  rotation_days = var.rotation_days
}

resource "cloudflare_account_token" "this" {
  account_id = var.account_id
  name       = "terra-${var.name}"

  policies = [for i, p in var.policies : {
    effect            = "allow"
    permission_groups = [for id in local.policy_group_ids[i] : { id = id }]
    # The v5 provider takes resources as a JSON object string. Cloudflare rejects a bare
    # "zone.*" on an account-owned token (error 1001): all zones must nest under the account.
    resources = p.all_zones ? jsonencode({
      "com.cloudflare.api.account.${var.account_id}" = { "com.cloudflare.api.account.zone.*" = "*" }
    }) : jsonencode(p.resources)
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
