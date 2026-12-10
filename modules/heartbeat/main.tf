# An outside heartbeat on Better Stack's free plan and the vault secret that carries its address to
# pons (spec 009; constitution X: the heartbeat for Alertmanager exists whenever the monitoring stack
# does). The provider token comes from BETTERUPTIME_API_TOKEN. Better Stack heartbeats have no
# severity or tags, so the name carries the severity, the runbook entry and the tag marker, as the
# site monitors do (spec 004).
#
# The address is a credential: whoever holds it can keep the heartbeat quiet. The provider does not
# mark `url` sensitive, so it is never an output; it goes only into the vault (research R2).
# Rotated without a code change: apply.yml `replace` on betteruptime_heartbeat.this (research R6).

locals {
  tags       = merge(var.tags, { managed_by = "terra" })
  tag_marker = "managed_by=terra env=${var.tags["env"]} stack=${var.tags["stack"]} role=${var.tags["role"]}"
}

resource "betteruptime_heartbeat" "this" {
  name = "${var.severity} ${var.runbook_entry} ${var.name} ${local.tag_marker}"

  # Better Stack opens an incident when no signal arrives within period + grace seconds (research R1).
  period = var.period_seconds
  grace  = var.alert_after_seconds - var.period_seconds

  # Email only, like the site monitors; nothing paid (research R4).
  email          = true
  sms            = false
  call           = false
  push           = false
  critical_alert = false

  # Paused until the monitoring system sends signals (FR-004); switching on changes only this (FR-005).
  paused = !var.enabled
}

# pons reads this with its own credential to configure Alertmanager (constitution VIII).
resource "oci_vault_secret" "this" {
  compartment_id = var.vault.compartment_id
  vault_id       = var.vault.vault_id
  key_id         = var.vault.key_id
  secret_name    = var.secret_name
  description    = "Address of the Better Stack heartbeat for ${var.name}; read by pons. Runbook: docs/runbook.md#${var.runbook_entry}."

  secret_content {
    content_type = "BASE64"
    content      = sensitive(base64encode(jsonencode({ url = betteruptime_heartbeat.this.url })))
  }

  freeform_tags = local.tags
}
