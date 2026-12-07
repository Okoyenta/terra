# METADATA
# title: Reserved public IP
# description: No server may have a public IP (constitution III).
# custom:
#   id: TERRA-OCI-002
#   avd_id: TERRA-OCI-002
#   severity: CRITICAL
#   short_code: no-public-ip
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.no_public_ip

import rego.v1

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_core_public_ip"
	res := result.new("Public IPs are not allowed; reach servers through Cloudflare Tunnel.", block)
}
