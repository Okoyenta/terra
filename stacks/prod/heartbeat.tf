# The outside heartbeat for prod's self-hosted monitoring (spec 009; constitution X). Alertmanager on
# `workers` (pons) sends a signal every minute; 5 minutes of silence alerts the owner. Created paused
# until the signals arrive; PR 3 of spec 009 sets monitoring_heartbeat_enabled. The address reaches
# pons only through the prod vault (pons-betterstack-heartbeat), never an output.
module "monitoring_heartbeat" {
  source = "../../modules/heartbeat"

  name        = "prod alertmanager"
  enabled     = var.monitoring_heartbeat_enabled
  secret_name = "pons-betterstack-heartbeat"
  vault       = local.vault
  tags        = merge(local.tags, { role = "monitoring" })
}
