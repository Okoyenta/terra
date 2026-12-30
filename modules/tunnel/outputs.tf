# Ids and names only: the token never leaves the vault (spec 004 FR-008, FR-025).

output "tunnel_id" {
  description = "UUID of the tunnel."
  value       = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

output "token_secret_id" {
  description = "OCID of the vault secret holding the tunnel token (never the token itself)."
  value       = oci_vault_secret.token.id
}

output "hostnames" {
  description = "Route label => fully qualified hostname."
  value       = local.hostnames
}

output "public_hostnames" {
  description = "Sorted hostnames with access = public (the sites); each gets an outside uptime monitor."
  value       = sort([for label, r in var.routes : local.hostnames[label] if r.access == "public"])
}

output "wildcard_hostnames" {
  description = "Domain => names routed here for it: *.<domain>, and <domain> itself when routed. Not in public_hostnames: they get no outside monitor (spec 017 FR-013)."
  value       = { for d, w in var.wildcards : d => concat(["*.${d}"], w.apex ? [d] : []) }
}

output "access_app_ids" {
  description = "Route label => Access application id, for the non-public routes."
  value       = { for k, a in cloudflare_zero_trust_access_application.this : k => a.id }
}

output "routes" {
  description = "Route label => hostname, service and access, as routed by this tunnel."
  value       = { for label, r in var.routes : label => merge(r, { hostname = local.hostnames[label] }) }
}

output "down_alert_id" {
  description = "Id of the tunnel-down notification policy."
  value       = cloudflare_notification_policy.down.id
}
