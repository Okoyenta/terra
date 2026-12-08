# The gate in front of an environment's admin hostnames (spec 004 FR-012, FR-015; research R8): one
# reusable policy for people (the owner's email) and one for CI (a service token), referenced by id
# from each Access application in modules/tunnel. The token's credentials go only to the vault.

locals {
  tags       = merge(var.tags, { managed_by = "terra" })
  tag_marker = "managed_by=terra env=${var.env} stack=${var.tags["stack"]}"
}

# Rotated without a code change: apply.yml `replace` on this address (research R8).
resource "cloudflare_zero_trust_access_service_token" "ci" {
  account_id = var.account_id
  name       = "${var.env}-ci"
  duration   = var.service_token_duration
}

resource "cloudflare_zero_trust_access_policy" "this" {
  for_each = {
    people = {
      decision = "allow"
      include  = [{ email = { email = var.owner_email } }]
    }
    ci = {
      decision = "non_identity"
      include  = [{ service_token = { token_id = cloudflare_zero_trust_access_service_token.ci.id } }]
    }
  }

  account_id = var.account_id
  name       = "${var.env}-${each.key}"
  decision   = each.value.decision
  include    = each.value.include
}

# pons and CI deploys read this with their own credential (constitution VIII).
resource "oci_vault_secret" "ci" {
  compartment_id = var.vault.compartment_id
  vault_id       = var.vault.vault_id
  key_id         = var.vault.key_id
  secret_name    = "pons-access-ci"
  description    = "Cloudflare Access service token ${var.env}-ci for SSH by CI; read by pons. Rotation: docs/runbook.md#access-token-rotate."

  secret_content {
    content_type = "BASE64"
    content = sensitive(base64encode(jsonencode({
      client_id     = cloudflare_zero_trust_access_service_token.ci.client_id
      client_secret = cloudflare_zero_trust_access_service_token.ci.client_secret
    })))
  }

  freeform_tags = local.tags
}

# An expired token silently breaks deploys, so its expiry is alerted (constitution X).
resource "cloudflare_notification_policy" "token_expiry" {
  account_id  = var.account_id
  name        = "[WARNING] ${var.env}-ci Access token expiring - runbook access-token-rotate"
  description = "WARNING. Runbook: docs/runbook.md#access-token-rotate. ${local.tag_marker}"
  alert_type  = "expiring_service_token_alert"
  enabled     = true

  mechanisms = {
    email = [{ id = var.owner_email }]
  }
}
