# Known-bad fixture: every resource here must be flagged by .trivy/checks (checks.yml proves it).
# Never referenced by any root.
resource "oci_objectstorage_bucket" "public" {
  compartment_id = "ocid1.compartment.oc1..fixture"
  namespace      = "fixture"
  name           = "fixture-public"
  access_type    = "ObjectRead"
}

resource "oci_core_public_ip" "reserved" {
  compartment_id = "ocid1.compartment.oc1..fixture"
  lifetime       = "RESERVED"
}

resource "oci_core_internet_gateway" "igw" {
  compartment_id = "ocid1.compartment.oc1..fixture"
  vcn_id         = "ocid1.vcn.oc1..fixture"
}

resource "oci_core_network_security_group_security_rule" "ssh_from_internet" {
  network_security_group_id = "ocid1.networksecuritygroup.oc1..fixture"
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = "0.0.0.0/0"
}
