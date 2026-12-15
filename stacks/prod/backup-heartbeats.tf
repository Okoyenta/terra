# Outside checks for the backup jobs (spec 013). Oracle refuses backups on the free MySQL, so pons's
# nightly dumps to R2 are the only real backups; a dead job cannot report its own death, and an alert
# from our own monitoring would die with it (the jobs and the monitoring share `workers`). Each job
# sends a signal to its own Better Stack heartbeat after a successful run; silence for its period plus
# grace emails the owner (runbook backup-silent).
#
# Every check is created paused and switched on by its own key in var.backup_heartbeats_enabled once
# its job signals (spec 013 FR-004, FR-005). The addresses are credentials (anyone holding one can
# fake a successful backup): each reaches pons only through its own prod vault secret, never an
# output. Rotate one without a code change: apply.yml `replace` on
# module.backup_heartbeat["<key>"].betteruptime_heartbeat.this (research R7).
#
# The keys are fixed: renaming one replaces its check and changes its address (needs a moved block).

locals {
  # period and alert-after in seconds: data-model.md Backup check; research R2.
  backup_heartbeats = {
    mysql_prod = {
      name                = "prod mysql backup"
      severity            = "CRITICAL"
      period_seconds      = 86400  # nightly
      alert_after_seconds = 108000 # 24 h + 6 h grace
      secret_name         = "pons-betterstack-backup-mysql-prod"
    }
    mysql_staging = {
      name                = "staging mysql backup"
      severity            = "WARNING"
      period_seconds      = 86400
      alert_after_seconds = 108000
      secret_name         = "pons-betterstack-backup-mysql-staging"
    }
    postgres_prod = {
      name                = "prod postgres backup"
      severity            = "CRITICAL"
      period_seconds      = 86400
      alert_after_seconds = 108000
      secret_name         = "pons-betterstack-backup-postgres-prod"
    }
    postgres_staging = {
      name                = "staging postgres backup"
      severity            = "WARNING"
      period_seconds      = 86400
      alert_after_seconds = 108000
      secret_name         = "pons-betterstack-backup-postgres-staging"
    }
    settings_export = {
      name                = "settings export"
      severity            = "WARNING"
      period_seconds      = 604800 # weekly
      alert_after_seconds = 691200 # 7 d + 1 d grace
      secret_name         = "pons-betterstack-settings-export"
    }
    restore_drill = {
      name                = "restore drill"
      severity            = "WARNING"
      period_seconds      = 2678400 # 31 days, so months of 28 to 31 days never alert
      alert_after_seconds = 2851200 # 31 d + 2 d grace
      secret_name         = "pons-betterstack-restore-drill"
    }
  }
}

module "backup_heartbeat" {
  source   = "../../modules/heartbeat"
  for_each = local.backup_heartbeats

  name                = each.value.name
  severity            = each.value.severity
  runbook_entry       = "backup-silent"
  period_seconds      = each.value.period_seconds
  alert_after_seconds = each.value.alert_after_seconds
  secret_name         = each.value.secret_name
  enabled             = lookup(var.backup_heartbeats_enabled, each.key, false)
  vault               = local.vault
  tags                = merge(local.tags, { role = "backup" })
}
