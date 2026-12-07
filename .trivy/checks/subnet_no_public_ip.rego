# METADATA
# title: Subnet allows public IPs
# description: Every subnet must set prohibit_public_ip_on_vnic = true (constitution III; spec 003 FR-002).
# custom:
#   id: TERRA-OCI-005
#   avd_id: TERRA-OCI-005
#   severity: CRITICAL
#   short_code: subnet-no-public-ip
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.subnet_no_public_ip

import rego.v1

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_core_subnet"
	not prohibits_public_ip(block)
	res := result.new("Subnets must set prohibit_public_ip_on_vnic = true.", block)
}

prohibits_public_ip(block) if {
	block.attributes.prohibit_public_ip_on_vnic.value == true
}
