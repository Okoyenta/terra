# Known-bad fixture for TERRA-OCI-009 (spec 006): every resource here must be flagged by
# .trivy/checks (checks.yml proves it). Never referenced by any root.

# Denied: mysql_version set (FR-007).
resource "oci_mysql_mysql_db_system" "versioned" {
  compartment_id          = "ocid1.compartment.oc1..fixture"
  availability_domain     = "fixture-AD-1"
  subnet_id               = "ocid1.subnet.oc1..fixture"
  shape_name              = "MySQL.Free"
  data_storage_size_in_gb = 50
  mysql_version           = "8.4.3"
}

# Denied: a HeatWave cluster (FR-005).
resource "oci_mysql_heat_wave_cluster" "analytics" {
  db_system_id = "ocid1.mysqldbsystem.oc1..fixture"
  shape_name   = "HeatWave.32GB"
  cluster_size = 1
}

# Denied: a user inside MySQL (FR-004).
resource "mysql_user" "app" {
  user = "app"
  host = "%"
}

# Denied: a mysql provider (FR-004).
provider "mysql" {
  endpoint = "10.10.2.20:3306"
  username = "dbadmin"
}
