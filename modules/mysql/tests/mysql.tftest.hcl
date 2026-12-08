# mysql module invariants on a plan with mocked providers (spec 006 FR-001 to FR-020;
# contracts/mysql-module.md Guarantees). What a plan cannot show, the lifecycle ignore list, is
# checked by scripts/tests/mysql-lifecycle.test.sh; forbidden resource types by TERRA-OCI-009.

mock_provider "oci" {
  override_during = plan
}

mock_provider "random" {
  override_during = plan
}

# A fixed fake password, so asserts can compare it with the DB system, the secret and the outputs.
override_resource {
  target          = random_password.admin
  override_during = plan
  values          = { result = "Mock-Passw0rd_fake.value+12345" }
}

override_resource {
  target          = oci_mysql_mysql_db_system.this
  override_during = plan
  # Overrides fill only computed values the configuration leaves unset: the provider would report
  # Oracle's version and configuration here, so null proves the configuration sets neither.
  values = {
    id               = "ocid1.mysqldbsystem.oc1.eu-frankfurt-1.mock"
    mysql_version    = null
    configuration_id = null
  }
}

override_resource {
  target          = oci_vault_secret.admin
  override_during = plan
  values          = { id = "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock-mysql-admin" }
}

override_resource {
  target          = oci_monitoring_alarm.storage
  override_during = plan
  values          = { id = "ocid1.alarm.oc1.eu-frankfurt-1.mock-storage" }
}

variables {
  env                 = "prod"
  compartment_id      = "ocid1.compartment.oc1..mock-prod"
  availability_domain = "Xyz1:EU-FRANKFURT-1-AD-1"
  subnet_id           = "ocid1.subnet.oc1.eu-frankfurt-1.mock-data"
  subnet_cidr         = "10.10.2.0/24"
  nsg_ids             = ["ocid1.networksecuritygroup.oc1.eu-frankfurt-1.mock-mysql"]
  vault = {
    compartment_id = "ocid1.compartment.oc1..mock-prod"
    vault_id       = "ocid1.vault.oc1.eu-frankfurt-1.mock"
    key_id         = "ocid1.key.oc1.eu-frankfurt-1.mock"
  }
  alarm_topic_id = "ocid1.onstopic.oc1.eu-frankfurt-1.mock"
  contact_email  = "owner@example.com"
  tags           = { env = "prod", stack = "prod" }
}

# --- US1: the free system, in the data subnet, at a fixed address -------------------------------

run "db_system_shape" {
  command = plan

  assert {
    condition = (
      oci_mysql_mysql_db_system.this.shape_name == "MySQL.Free" &&
      oci_mysql_mysql_db_system.this.data_storage_size_in_gb == 50 &&
      oci_mysql_mysql_db_system.this.is_highly_available == false
    )
    error_message = "The DB system must be the free shape, 50 GB, standalone (data-model.md Main database .shape_name, .data_storage_size_in_gb, .is_highly_available)."
  }

  assert {
    condition     = oci_mysql_mysql_db_system.this.data_storage[0].is_auto_expand_storage_enabled == false
    error_message = "Storage auto-expand must be off: the free system's storage is fixed (data-model.md Main database .data_storage.is_auto_expand_storage_enabled)."
  }

  assert {
    condition = (
      oci_mysql_mysql_db_system.this.display_name == "prod-mysql" &&
      oci_mysql_mysql_db_system.this.hostname_label == "mysql" &&
      oci_mysql_mysql_db_system.this.admin_username == "dbadmin"
    )
    error_message = "Name, hostname label and admin username must be prod-mysql, mysql and dbadmin (data-model.md Main database .display_name, .hostname_label, .admin_username)."
  }

  assert {
    condition = (
      oci_mysql_mysql_db_system.this.subnet_id == var.subnet_id &&
      oci_mysql_mysql_db_system.this.ip_address == "10.10.2.20" &&
      oci_mysql_mysql_db_system.this.port == 3306
    )
    error_message = "The DB system must sit in the data subnet at 10.10.2.20:3306 (data-model.md Main database .subnet, .ip_address)."
  }

  assert {
    condition     = oci_mysql_mysql_db_system.this.nsg_ids == toset(var.nsg_ids)
    error_message = "The DB system must be in the mysql NSG and no other (FR-002; data-model.md Main database .nsg_ids)."
  }
}

run "rejects_no_nsg" {
  command = plan

  variables {
    nsg_ids = []
  }

  expect_failures = [var.nsg_ids]
}

run "rejects_two_nsgs" {
  command = plan

  variables {
    nsg_ids = ["ocid1.networksecuritygroup.oc1..a", "ocid1.networksecuritygroup.oc1..b"]
  }

  expect_failures = [var.nsg_ids]
}

run "rejects_subnet_too_small_for_the_address" {
  command = plan

  variables {
    subnet_cidr = "10.10.2.0/28"
  }

  expect_failures = [var.subnet_cidr]
}

run "rejects_reserved_host_number" {
  command = plan

  variables {
    host_number = 1
  }

  expect_failures = [var.host_number]
}

run "rejects_unknown_env" {
  command = plan

  variables {
    env = "staging"
  }

  expect_failures = [var.env]
}

run "outputs" {
  command = plan

  assert {
    condition     = output.endpoint.host == "10.10.2.20" && output.endpoint.port == 3306
    error_message = "endpoint must give the fixed address and port 3306 (FR-003)."
  }

  assert {
    condition = (
      output.id == "ocid1.mysqldbsystem.oc1.eu-frankfurt-1.mock" &&
      output.admin_secret_id == "ocid1.vaultsecret.oc1.eu-frankfurt-1.mock-mysql-admin" &&
      output.alarm_ids.storage == "ocid1.alarm.oc1.eu-frankfurt-1.mock-storage"
    )
    error_message = "id, admin_secret_id and alarm_ids must be the OCIDs, never values."
  }

  assert {
    condition = !anytrue([
      for v in [output.id, output.admin_secret_id, output.endpoint.host, output.alarm_ids.storage] :
      strcontains(v, "Mock-Passw0rd_fake.value+12345")
    ])
    error_message = "No output may carry the admin password (FR-014)."
  }
}

# --- US3: protected, never rebuilt by upgrades, maintenance in the owner's window ----------------

run "protection" {
  command = plan

  assert {
    condition = (
      oci_mysql_mysql_db_system.this.deletion_policy[0].is_delete_protected == true &&
      oci_mysql_mysql_db_system.this.deletion_policy[0].final_backup == "REQUIRE_FINAL_BACKUP" &&
      oci_mysql_mysql_db_system.this.deletion_policy[0].automatic_backup_retention == "RETAIN"
    )
    error_message = "Deletion protection must be on, with a final backup and retained backups (FR-006; data-model.md Main database .deletion_policy)."
  }

  assert {
    condition = (
      oci_mysql_mysql_db_system.this.backup_policy[0].is_enabled == true &&
      oci_mysql_mysql_db_system.this.backup_policy[0].retention_in_days == 1 &&
      oci_mysql_mysql_db_system.this.backup_policy[0].window_start_time == "04:00" &&
      oci_mysql_mysql_db_system.this.backup_policy[0].pitr_policy[0].is_enabled == false
    )
    error_message = "Automatic backups must stay on, 1 day, at 04:00 UTC, without PITR (FR-010; data-model.md Main database .backup_policy)."
  }

  assert {
    condition = (
      oci_mysql_mysql_db_system.this.mysql_version == null &&
      oci_mysql_mysql_db_system.this.configuration_id == null
    )
    error_message = "mysql_version and configuration_id must never be set (FR-007; data-model.md Main database .mysql_version, .configuration_id)."
  }
}

run "maintenance" {
  command = plan

  assert {
    condition     = oci_mysql_mysql_db_system.this.maintenance[0].window_start_time == "sun 05:00"
    error_message = "The maintenance window must default to sun 05:00 UTC (FR-008; data-model.md Main database .maintenance.window_start_time)."
  }
}

run "maintenance_follows_the_input" {
  command = plan

  variables {
    maintenance_window_start = "sat 22:30"
  }

  assert {
    condition     = oci_mysql_mysql_db_system.this.maintenance[0].window_start_time == "sat 22:30"
    error_message = "The maintenance window must be the input."
  }
}

run "rejects_maintenance_in_words" {
  command = plan

  variables {
    maintenance_window_start = "sunday 5am"
  }

  expect_failures = [var.maintenance_window_start]
}

run "rejects_maintenance_hour_24" {
  command = plan

  variables {
    maintenance_window_start = "sun 24:00"
  }

  expect_failures = [var.maintenance_window_start]
}

run "rejects_maintenance_upper_case" {
  command = plan

  variables {
    maintenance_window_start = "SUN 05:00"
  }

  expect_failures = [var.maintenance_window_start]
}

# --- US5: the password exists only in the vault and the database --------------------------------

run "admin_secret" {
  command = plan

  assert {
    condition     = oci_vault_secret.admin.secret_name == "pons-mysql-admin"
    error_message = "The admin secret must be named pons-mysql-admin, the name pons may read (FR-015; data-model.md Admin secret .secret_name)."
  }

  assert {
    condition = (
      oci_vault_secret.admin.vault_id == var.vault.vault_id &&
      oci_vault_secret.admin.key_id == var.vault.key_id &&
      oci_vault_secret.admin.compartment_id == var.vault.compartment_id
    )
    error_message = "The secret must be in the environment's vault, under its key (data-model.md Admin secret .vault / key)."
  }

  assert {
    condition = (
      jsondecode(base64decode(oci_vault_secret.admin.secret_content[0].content)).username == "dbadmin" &&
      jsondecode(base64decode(oci_vault_secret.admin.secret_content[0].content)).password == "Mock-Passw0rd_fake.value+12345"
    )
    error_message = "The secret must hold the admin username and the generated password (data-model.md Admin secret .content)."
  }

  assert {
    condition     = oci_mysql_mysql_db_system.this.admin_password == "Mock-Passw0rd_fake.value+12345"
    error_message = "The DB system's admin password must be the generated one (FR-013)."
  }
}

run "password_rules" {
  command = plan

  assert {
    condition = (
      random_password.admin.length == 30 &&
      random_password.admin.min_upper == 2 &&
      random_password.admin.min_lower == 2 &&
      random_password.admin.min_numeric == 2 &&
      random_password.admin.min_special == 2 &&
      random_password.admin.override_special == "-_.!#%+="
    )
    error_message = "The password must meet the provider's rules and avoid quotes, @, /, : and $ (data-model.md Admin password .length, .min_upper, .min_lower, .min_numeric, .min_special, .override_special)."
  }
}

# --- US6: the storage alarm --------------------------------------------------------------------

run "storage_alarm" {
  command = plan

  assert {
    condition = (
      oci_monitoring_alarm.storage.display_name == "prod-mysql-storage" &&
      oci_monitoring_alarm.storage.namespace == "oci_mysql_database" &&
      oci_monitoring_alarm.storage.severity == "WARNING"
    )
    error_message = "The storage alarm must be prod-mysql-storage, WARNING, on oci_mysql_database (data-model.md Storage alarm .display_name, .namespace, .severity)."
  }

  assert {
    condition = (
      strcontains(oci_monitoring_alarm.storage.query, "ocid1.mysqldbsystem.oc1.eu-frankfurt-1.mock") &&
      endswith(oci_monitoring_alarm.storage.query, "> 70")
    )
    error_message = "The alarm must watch this DB system and fire above 70% (FR-017; data-model.md Storage alarm .query)."
  }

  assert {
    condition = (
      oci_monitoring_alarm.storage.destinations == tolist([var.alarm_topic_id]) &&
      strcontains(oci_monitoring_alarm.storage.body, "docs/runbook.md#mysql-storage") &&
      oci_monitoring_alarm.storage.pending_duration == "PT5M" &&
      oci_monitoring_alarm.storage.repeat_notification_duration == "PT24H"
    )
    error_message = "The alarm must send to the topic and name its runbook entry (FR-018; data-model.md Storage alarm .destinations, .body, .pending_duration / repeat)."
  }
}

run "rejects_alarm_too_late" {
  command = plan

  variables {
    storage_alarm_percent = 99
  }

  expect_failures = [var.storage_alarm_percent]
}

# --- US7: tags ---------------------------------------------------------------------------------

run "tags" {
  command = plan

  assert {
    condition = alltrue([
      for t in [
        oci_mysql_mysql_db_system.this.freeform_tags,
        oci_vault_secret.admin.freeform_tags,
        oci_monitoring_alarm.storage.freeform_tags,
      ] : t["env"] == "prod" && t["role"] == "mysql" && t["stack"] == "prod" && t["managed_by"] == "terra"
    ])
    error_message = "The DB system, the secret and the alarm must carry env, role = mysql, stack and managed_by = terra (FR-019; data-model.md Main database .freeform_tags, Admin secret .freeform_tags, Storage alarm .freeform_tags)."
  }
}
