# One Cloudflare Tunnel for one server: its routes, its hostnames and its token (spec 004 research R4,
# R6). The token is built here from a Terraform-held secret, so no plan ever reads a credential from
# Cloudflare, and it is written only to the environment's vault, where the server reads it at first
# boot. Access applications are in access.tf. Used unchanged by prod, uat and dev.

locals {
  name = "${var.env}-${var.role}"
  tags = merge(var.tags, { role = var.role, managed_by = "terra" })

  # Cloudflare objects have no freeform tags on these plans: they carry the tags as this marker in
  # a comment, name or description (plan.md gate 10, Complexity Tracking).
  tag_marker = "managed_by=terra env=${var.env} stack=${var.tags["stack"]} role=${var.role}"

  hostnames = { for label, r in var.routes : label => (label == "@" ? var.zone_name : "${label}.${var.zone_name}") }

  # Domains whose own name is routed too (spec 017).
  apexes = { for d, w in var.wildcards : d => w if w.apex }

  # Run token format documented by Cloudflare: account tag, tunnel id and secret (research R4).
  token = base64encode(jsonencode({
    a = var.account_id
    t = cloudflare_zero_trust_tunnel_cloudflared.this.id
    s = random_bytes.secret.base64
  }))
}

# The tunnel secret. Rotated without a code change: apply.yml `replace` on this address
# (research R5; stacks/prod/README.md "Rotating credentials").
resource "random_bytes" "secret" {
  length = 32
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "this" {
  account_id    = var.account_id
  name          = local.name
  config_src    = "cloudflare"
  tunnel_secret = random_bytes.secret.base64
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id

  config = {
    ingress = concat(
      [for label in sort(keys(var.routes)) : {
        hostname = local.hostnames[label]
        service  = var.routes[label].service
      }],
      # The first rule that matches wins, so a domain's own rules follow every exact name. This is why "*"
      # is not a route label: it sorts before all of them and would take auth, staging and ssh-<role>
      # (spec 017 research R7).
      [for d in sort(keys(local.apexes)) : { hostname = d, service = local.apexes[d].service }],
      [for d in sort(keys(var.wildcards)) : { hostname = "*.${d}", service = var.wildcards[d].service }],
      # Anything else that reaches the tunnel is refused.
      [{ service = "http_status:404" }],
    )
  }
}

resource "cloudflare_dns_record" "this" {
  for_each = var.routes

  zone_id = var.zone_id
  name    = local.hostnames[each.key]
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = local.tag_marker
}

# Every name of a listed domain that has no record of its own (spec 017). Public by design: an Access
# application matches exact names only, and a protected name keeps its own record and application.
resource "cloudflare_dns_record" "wildcard" {
  for_each = var.wildcards

  zone_id = each.value.zone_id
  name    = "*.${each.key}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = local.tag_marker
}

resource "cloudflare_dns_record" "apex" {
  for_each = local.apexes

  zone_id = each.value.zone_id
  name    = each.key
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = local.tag_marker
}

# The server reads this at first boot with its instance identity (constitution VII).
resource "oci_vault_secret" "token" {
  compartment_id = var.vault.compartment_id
  vault_id       = var.vault.vault_id
  key_id         = var.vault.key_id
  secret_name    = "server-${var.role}-tunnel-token"
  description    = "Cloudflare tunnel token of ${local.name}; read by the server at first boot. Rotation: docs/runbook.md#tunnel-token-rotate."

  secret_content {
    content_type = "BASE64"
    # The provider does not mark this attribute sensitive; this keeps the token out of plans (FR-008).
    content = sensitive(base64encode(local.token))
  }

  freeform_tags = local.tags
}

# Tells the owner when this tunnel goes down (constitution X, FR-017; research R11). A tunnel that
# never connected is "inactive", not "down": the post-apply check covers first boot.
resource "cloudflare_notification_policy" "down" {
  account_id  = var.account_id
  name        = "[CRITICAL] ${local.name} tunnel down - runbook tunnel-down"
  description = "CRITICAL. Runbook: docs/runbook.md#tunnel-down. ${local.tag_marker}"
  alert_type  = "tunnel_health_event"
  # Off only for a tunnel that is idle by design (spec 005 R11); the policy stays visible in code.
  enabled = var.alert_on_down

  filters = {
    tunnel_id  = [cloudflare_zero_trust_tunnel_cloudflared.this.id]
    new_status = ["TUNNEL_STATUS_TYPE_DOWN"]
  }

  mechanisms = {
    email = [{ id = var.alert_email }]
  }
}
