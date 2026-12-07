# METADATA
# title: Standing bastion session
# description: terra enables the bastion but never creates a session (constitution III; spec 003 FR-011).
# custom:
#   id: TERRA-OCI-007
#   avd_id: TERRA-OCI-007
#   severity: CRITICAL
#   short_code: no-bastion-session
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.no_bastion_session

import rego.v1

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_bastion_session"
	res := result.new("Bastion sessions are opened by hand during an incident, never by terra.", block)
}
