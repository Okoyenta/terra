# METADATA
# title: Internet gateway
# description: VCNs have no internet gateway; egress uses NAT, Oracle services the service gateway (constitution III).
# custom:
#   id: TERRA-OCI-003
#   avd_id: TERRA-OCI-003
#   severity: CRITICAL
#   short_code: no-internet-gateway
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.no_internet_gateway

import rego.v1

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_core_internet_gateway"
	res := result.new("Internet gateways are not allowed; use the NAT and service gateways.", block)
}
