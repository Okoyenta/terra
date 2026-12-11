# The handover to pons (spec 010 FR-018; data-model.md Outputs): addresses, tags, hostnames and the
# ids of the secrets pons reads, never a secret's value. Changing one needs a linked pons change.

output "server_private_ips" {
  description = "Private IP of the dev server, by role."
  value       = { for k, s in module.server : k => s.private_ip }
}

output "server_ids" {
  description = "Instance OCID of the dev server, by role (dev-power.sh finds it by name; informative)."
  value       = { for k, s in module.server : k => s.id }
}

output "inventory_tags" {
  description = "Tags pons's dynamic inventory groups by (role is added per server)."
  value       = merge(local.tags, { managed_by = "terra" })
}

output "ssh_hostnames" {
  description = "Where SSH reaches each dev server, through its tunnel and Access."
  value       = { for k, t in module.tunnel : k => t.hostnames["ssh-${k}"] }
}

output "code_hostname" {
  description = "T3 Code's hostname, behind Access for the owner only."
  value       = module.tunnel["dev"].hostnames["code"]
}

output "vscode_hostname" {
  description = "VS Code in the browser (code-server): its hostname, behind Access for the owner only."
  value       = module.tunnel["dev"].hostnames["vscode"]
}

output "tunnel_token_secret_ids" {
  description = "Vault secret OCIDs of the tunnel tokens by role (never the tokens)."
  value       = { for k, t in module.tunnel : k => t.token_secret_id }
}

output "access_ci_secret_id" {
  description = "Vault secret OCID of pons-access-ci in dev-vault, the dev-ci Access token's credentials."
  value       = module.access.ci_secret_id
}

output "alert_topic_id" {
  description = "The dev-alerts topic, where the dev server's alarms go (never prod-alerts)."
  value       = module.alerts.topic_id
}

output "compartment_id" {
  description = "OCID of ai/dev: apply.yml's first-boot stop uses it, and it is the value of the dev-operator environment's DEV_COMPARTMENT_ID (runbook dev-power)."
  value       = local.compartment_id
}

output "tunnel_ids" {
  description = "Cloudflare tunnel id of each dev server, by role: apply.yml waits for it to turn healthy before the first stop (research R2)."
  value       = { for k, t in module.tunnel : k => t.tunnel_id }
}
