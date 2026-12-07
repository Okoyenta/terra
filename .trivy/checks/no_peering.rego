# METADATA
# title: Network peering
# description: Environment networks are never peered or attached to a routing gateway (constitution IV; spec 003 FR-005).
# custom:
#   id: TERRA-OCI-006
#   avd_id: TERRA-OCI-006
#   severity: CRITICAL
#   short_code: no-peering
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.no_peering

import rego.v1

peering_types := {
	"oci_core_drg",
	"oci_core_drg_attachment",
	"oci_core_local_peering_gateway",
	"oci_core_remote_peering_connection",
}

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type in peering_types
	res := result.new(sprintf("%s is not allowed: environments stay isolated (constitution IV).", [block.type]), block)
}
