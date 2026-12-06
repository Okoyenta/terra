# METADATA
# title: Ingress from the internet
# description: No NSG rule may allow inbound traffic from 0.0.0.0/0 or ::/0 (constitution III).
# custom:
#   id: TERRA-OCI-004
#   avd_id: TERRA-OCI-004
#   severity: CRITICAL
#   short_code: no-internet-ingress
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.no_internet_ingress

import rego.v1

open_cidrs := {"0.0.0.0/0", "::/0"}

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_core_network_security_group_security_rule"
	upper(block.attributes.direction.value) == "INGRESS"
	source := block.attributes.source
	source.value in open_cidrs
	res := result.new(sprintf("Ingress from %s is not allowed.", [source.value]), source)
}
