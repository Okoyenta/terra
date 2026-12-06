# METADATA
# title: Object Storage bucket allows public access
# description: Buckets must keep access_type NoPublicAccess (constitution III, VII).
# custom:
#   id: TERRA-OCI-001
#   avd_id: TERRA-OCI-001
#   severity: CRITICAL
#   short_code: no-public-bucket
#   input:
#     selector:
#       - type: terraform-raw
package user.terra.oci.no_public_bucket

import rego.v1

deny contains res if {
	some block in input.modules[_].blocks
	block.kind == "resource"
	block.type == "oci_objectstorage_bucket"
	access := block.attributes.access_type
	is_string(access.value)
	access.value != "NoPublicAccess"
	res := result.new("Bucket access_type must be NoPublicAccess.", access)
}
