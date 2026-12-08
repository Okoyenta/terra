# The handover uat.yml lists after a create (spec 005 FR-004, research R13): what pons needs to reach
# the uat server, and what a second create or the destroy needs to know. Ids only, never a secret.

output "ssh_hostname" {
  description = "Where SSH reaches the uat server, through the permanent uat tunnel and Access."
  value       = var.ssh_hostname
}

output "private_ips" {
  description = "Private IP of each uat server, keyed by role."
  value       = { for k, s in module.server : k => s.private_ip }
}

output "instance_ids" {
  description = "Instance OCID of each uat server, keyed by role."
  value       = { for k, s in module.server : k => s.id }
}

output "tags" {
  description = "Tags pons's dynamic inventory groups by (role is added per server)."
  value       = merge(local.tags, { managed_by = "terra" })
}

output "compartment" {
  description = "The compartment pons's inventory reads: name and OCID."
  value       = { name = "ai/uat", id = local.compartment_id }
}

output "access_secret_id" {
  description = "OCID of pons-access-ci in uat-vault (the uat-ci Access token for ssh-uat); pons reads the value with its own credential."
  value       = data.oci_vault_secrets.access_ci.secrets[0].id
}

output "branch" {
  description = "Branch this uat was created from."
  value       = var.run_branch
}

output "commit" {
  description = "Commit this uat was created from; destroy checks it out (research R8)."
  value       = var.run_commit
}

output "created_at" {
  description = "When this uat was created (informative; the reaper uses OCI's own creation time)."
  value       = time_static.created_at.rfc3339
}

output "alert_topic" {
  description = "Where the uat server's alarms go: the low-priority uat-alerts topic (FR-013), never prod-alerts."
  value       = { name = "uat-alerts", id = local.alert_topic_id }
}
