# The company's main database: the MySQL HeatWave Always Free system in the environment's private
# data subnet (spec 006). terra creates the system and its admin account only; every database,
# user and grant inside MySQL belongs to pons (constitution VIII). It is protected against deletion
# and never rebuilt by the provider's own upgrades (constitution VI).

locals {
  name = "${var.env}-mysql"
  tags = merge(var.tags, { role = "mysql", managed_by = "terra" })

  admin_username = "dbadmin"
}

# Generated here and never handled by a person (FR-013). Held in state, which is private
# (constitution VII). Rotation, with no code change (research R7; runbook mysql-admin-rotate):
#   1. apply.yml with replace = module.mysql.random_password.admin writes a new secret version;
#      the DB system is untouched, because admin_password is ignored below;
#   2. pons's rotation playbook logs in with the PREVIOUS version and sets the CURRENT one.
resource "random_password" "admin" {
  length           = 30
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "-_.!#%+="
}

resource "oci_mysql_mysql_db_system" "this" {
  compartment_id      = var.compartment_id
  display_name        = local.name
  availability_domain = var.availability_domain

  # The free system's fixed values (research R2). The free shape cannot grow.
  shape_name              = "MySQL.Free"
  data_storage_size_in_gb = 50
  is_highly_available     = false

  data_storage {
    is_auto_expand_storage_enabled = false
  }

  # Private data subnet, only the mysql NSG (3306 from db-client), a fixed address (FR-002, FR-003).
  subnet_id      = var.subnet_id
  nsg_ids        = var.nsg_ids
  ip_address     = cidrhost(var.subnet_cidr, var.host_number)
  hostname_label = "mysql"
  port           = 3306

  admin_username = local.admin_username
  admin_password = random_password.admin.result

  # mysql_version and configuration_id are never set: Oracle upgrades the free system itself, and a
  # changed version would force a rebuild (FR-007).

  deletion_policy {
    is_delete_protected        = true
    final_backup               = "REQUIRE_FINAL_BACKUP"
    automatic_backup_retention = "RETAIN"
  }

  # The provider refuses to change backup_policy and maintenance in the same request: a later change
  # to either goes in its own PR (research R6; runbook mysql-maintenance).
  backup_policy {
    is_enabled        = true
    retention_in_days = 1
    window_start_time = var.backup_window_start

    pitr_policy {
      is_enabled = false
    }
  }

  maintenance {
    window_start_time = var.maintenance_window_start
  }

  customer_contacts {
    email = var.contact_email
  }

  freeform_tags = local.tags

  lifecycle {
    # mysql_version and configuration_id: Oracle's upgrades must never show as a change or force a
    # rebuild (FR-007). admin_password: not updatable in the provider, so a rotation would rebuild
    # the database; rotation goes through the vault secret and pons instead (research R7).
    # availability_domain: not updatable; a change in the region's AD list must never rebuild.
    # TERRA-OCI-009 / scripts/tests/mysql-lifecycle.test.sh fail if any name is removed.
    ignore_changes = [mysql_version, configuration_id, admin_password, availability_domain]
  }
}

# The only place the password is kept besides the database: pons reads it by name with its own
# credential (FR-013, FR-015). The value is never an output.
resource "oci_vault_secret" "admin" {
  compartment_id = var.vault.compartment_id
  vault_id       = var.vault.vault_id
  key_id         = var.vault.key_id
  secret_name    = "pons-mysql-admin"
  description    = "Admin account of ${local.name}; read by pons to create databases and users. Rotation: docs/runbook.md#mysql-admin-rotate."

  secret_content {
    content_type = "BASE64"
    content = sensitive(base64encode(jsonencode({
      username = local.admin_username
      password = random_password.admin.result
    })))
  }

  freeform_tags = local.tags
}
