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

resource "oci_core_subnet" "public" {
  compartment_id             = "ocid1.compartment.oc1..fixture"
  vcn_id                     = "ocid1.vcn.oc1..fixture"
  cidr_block                 = "10.99.1.0/24"
  prohibit_public_ip_on_vnic = false
}

resource "oci_core_drg" "hub" {
  compartment_id = "ocid1.compartment.oc1..fixture"
}

resource "oci_core_local_peering_gateway" "peer" {
  compartment_id = "ocid1.compartment.oc1..fixture"
  vcn_id         = "ocid1.vcn.oc1..fixture"
}

resource "oci_bastion_session" "standing" {
  bastion_id = "ocid1.bastion.oc1..fixture"
  key_details {
    public_key_content = "ssh-ed25519 AAAAfixture"
  }
  target_resource_details {
    session_type = "PORT_FORWARDING"
  }
}
