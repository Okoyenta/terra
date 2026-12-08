# METADATA
# title: Main database stays managed by terra's rules
# description: The MySQL DB system never sets a version, no provider-only HeatWave cluster is added, and nothing inside MySQL is created by terra (constitution VI, VIII, IX; spec 006 FR-004, FR-005, FR-007).
# custom:
#   id: TERRA-OCI-009
#   avd_id: TERRA-OCI-009
#   severity: CRITICAL
#   short_code: mysql-protected
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.mysql_protected

import rego.v1

# A version set in code is rebuilt when Oracle upgrades the free system (FR-007).
deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_mysql_mysql_db_system"
	block.attributes.mysql_version
	res := result.new("mysql_version must not be set: a changed version rebuilds the database (constitution VI).", block)
}

# HeatWave analytics is a provider-only feature (FR-005).
deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_mysql_heat_wave_cluster"
	res := result.new("A HeatWave cluster is a provider-only feature; it needs an ADR first (constitution IX).", block)
}

# Databases, users and grants inside MySQL belong to pons (FR-004).
deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	startswith(block.type, "mysql_")
	res := result.new(sprintf("%s creates something inside MySQL; that is pons's job (constitution VIII).", [block.type]), block)
}

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "provider"
	block.name == "mysql"
	res := result.new("terra must not configure a mysql provider: databases and users belong to pons (constitution VIII).", block)
}
