# Network module invariants on a plan with a mocked provider (spec 003 FR-013, FR-014;
# contracts/network-module.md "Plan tests"). Static guarantees (no internet gateway, no peering,
# no bastion session) are trivy checks in .trivy/checks (research R7).

mock_provider "oci" {
  override_during = plan
}

# The services list cannot be mocked by default; give it the region's "all services" entry.
override_data {
  target = data.oci_core_services.this
  values = {
    services = [{
      id          = "ocid1.service.oc1.eu-frankfurt-1.mock"
      name        = "All FRA Services In Oracle Services Network"
      cidr_block  = "all-fra-services-in-oracle-services-network"
      description = "mock"
    }]
  }
}

# Computed ids are unknown in a plan; fixed, distinct ids let the tests compare references.
override_resource {
  target          = oci_core_nat_gateway.this
  override_during = plan
  values          = { id = "ocid1.natgateway.oc1..mock" }
}

override_resource {
  target          = oci_core_service_gateway.this
  override_during = plan
  values          = { id = "ocid1.servicegateway.oc1..mock" }
}

override_resource {
  target          = oci_core_default_security_list.this
  override_during = plan
  values          = { id = "ocid1.securitylist.oc1..mock-default" }
}

override_resource {
  target          = oci_core_security_list.bastion
  override_during = plan
  values          = { id = "ocid1.securitylist.oc1..mock-bastion" }
}

override_resource {
  target          = oci_core_default_route_table.this
  override_during = plan
  values          = { id = "ocid1.routetable.oc1..mock-default" }
}

override_resource {
  target          = oci_core_route_table.this["app"]
  override_during = plan
  values          = { id = "ocid1.routetable.oc1..mock-app" }
}

override_resource {
  target          = oci_core_route_table.this["data"]
  override_during = plan
  values          = { id = "ocid1.routetable.oc1..mock-data" }
}

override_resource {
  target          = oci_core_subnet.this["app"]
  override_during = plan
  values          = { id = "ocid1.subnet.oc1..mock-app" }
}

override_resource {
  target          = oci_core_network_security_group.this["internal"]
  override_during = plan
  values          = { id = "ocid1.networksecuritygroup.oc1..mock-internal" }
}

override_resource {
  target          = oci_core_network_security_group.this["db-client"]
  override_during = plan
  values          = { id = "ocid1.networksecuritygroup.oc1..mock-db-client" }
}

override_resource {
  target          = oci_core_network_security_group.this["mysql"]
  override_during = plan
  values          = { id = "ocid1.networksecuritygroup.oc1..mock-mysql" }
}

# A fixed private endpoint address inside the app subnet, so the SSH rule can be checked.
override_resource {
  target          = oci_bastion_bastion.this
  override_during = plan
  values          = { private_endpoint_ip_address = "10.10.1.10" }
}

variables {
  env            = "test"
  compartment_id = "ocid1.compartment.oc1..mock"
  cidr           = "10.10.0.0/16"
  subnets = {
    app  = { cidr = "10.10.1.0/24" }
    data = { cidr = "10.10.2.0/24" }
  }
  bastion_client_cidrs = ["192.0.2.1/32"]
  tags                 = { env = "test", stack = "test" }
}

# --- US1: private by default, routes only to NAT and the service gateway ---------------------

run "private_by_default" {
  command = plan

  assert {
    condition     = alltrue([for s in oci_core_subnet.this : s.prohibit_public_ip_on_vnic && s.prohibit_internet_ingress])
    error_message = "Every subnet must prohibit public IPs and internet ingress (FR-002)."
  }

  assert {
    condition     = oci_core_vcn.this.cidr_blocks == tolist(["10.10.0.0/16"]) && oci_core_vcn.this.display_name == "test-vcn"
    error_message = "The VCN must carry the given range and the name <env>-vcn."
  }

  assert {
    condition     = alltrue([for s in oci_core_subnet.this : s.freeform_tags["managed_by"] == "terra" && s.freeform_tags["env"] == "test"])
    error_message = "Resources must carry env, stack and managed_by = terra (constitution X)."
  }
}

run "routes_only_to_nat_and_sgw" {
  command = plan

  assert {
    condition     = alltrue([for rt in oci_core_route_table.this : length(rt.route_rules) == 2])
    error_message = "Each subnet route table must have exactly two rules (FR-004)."
  }

  assert {
    condition = alltrue([for rt in oci_core_route_table.this : anytrue([
      for r in rt.route_rules : r.destination == "0.0.0.0/0" && r.destination_type == "CIDR_BLOCK" && r.network_entity_id == oci_core_nat_gateway.this.id
    ])])
    error_message = "Internet-bound traffic must go to the NAT gateway (FR-004)."
  }

  assert {
    condition = alltrue([for rt in oci_core_route_table.this : anytrue([
      for r in rt.route_rules : r.destination_type == "SERVICE_CIDR_BLOCK" && r.network_entity_id == oci_core_service_gateway.this.id
    ])])
    error_message = "Oracle services traffic must go to the service gateway (FR-004)."
  }

  assert {
    condition     = alltrue([for k, s in oci_core_subnet.this : s.route_table_id == oci_core_route_table.this[k].id])
    error_message = "Each subnet must use its own route table."
  }

  assert {
    condition     = oci_core_nat_gateway.this.block_traffic == false
    error_message = "The NAT gateway must pass outbound traffic."
  }
}

# --- US2: the cloud's defaults are taken over; the security list and route table are empty ----

run "default_security_list_empty" {
  command = plan

  assert {
    condition     = length(oci_core_default_security_list.this.ingress_security_rules) == 0 && length(oci_core_default_security_list.this.egress_security_rules) == 0
    error_message = "The default security list must hold no rules (FR-006)."
  }

  assert {
    condition     = oci_core_subnet.this["data"].security_list_ids == toset([oci_core_default_security_list.this.id])
    error_message = "A subnet without the bastion must use only the emptied default security list."
  }

  assert {
    condition     = oci_core_subnet.this["app"].security_list_ids == toset([oci_core_default_security_list.this.id, oci_core_security_list.bastion.id])
    error_message = "The bastion's subnet must add only the bastion's list to the emptied default one."
  }
}

run "bastion_may_only_ssh_into_the_network" {
  command = plan

  assert {
    condition     = length(oci_core_security_list.bastion.ingress_security_rules) == 0
    error_message = "The bastion's list must let nothing in (FR-006)."
  }

  assert {
    condition = (
      length(oci_core_security_list.bastion.egress_security_rules) == 1
      && alltrue([for r in oci_core_security_list.bastion.egress_security_rules :
        r.protocol == "6" && r.destination == "10.10.0.0/16"
        && alltrue([for o in r.tcp_options : o.min == 22 && o.max == 22])
      ])
    )
    error_message = "The bastion's list may only open SSH to the network's own range (research R5)."
  }

  assert {
    condition     = oci_core_security_list.bastion.display_name == "test-sl-bastion"
    error_message = "The bastion's list is named <env>-sl-bastion (FR-018)."
  }
}

run "default_route_table_empty" {
  command = plan

  assert {
    condition     = length(oci_core_default_route_table.this.route_rules) == 0
    error_message = "The default route table must hold no routes (FR-006)."
  }

  assert {
    condition     = alltrue([for s in oci_core_subnet.this : s.route_table_id != oci_core_default_route_table.this.id])
    error_message = "No subnet may use the default route table."
  }
}

run "default_dhcp_vcn_resolver" {
  command = plan

  assert {
    condition = anytrue([for o in oci_core_default_dhcp_options.this.options :
    o.type == "DomainNameServer" && o.server_type == "VcnLocalPlusInternet"])
    error_message = "The default DHCP options must keep the VCN resolver."
  }

  assert {
    condition = anytrue([for o in oci_core_default_dhcp_options.this.options :
    o.type == "SearchDomain" && o.search_domain_names == tolist(["test.oraclevcn.com"])])
    error_message = "The default DHCP options must keep the <env>.oraclevcn.com search domain."
  }
}

# --- US3: security groups ----------------------------------------------------------------------

run "no_inbound_from_outside" {
  command = plan

  assert {
    condition = alltrue([for r in oci_core_network_security_group_security_rule.this :
      r.direction != "INGRESS" || (
        r.source_type == "NETWORK_SECURITY_GROUP" && contains([for n in oci_core_network_security_group.this : n.id], r.source)
        ) || (
        r.source_type == "CIDR_BLOCK" && endswith(r.source, "/32") &&
        cidrhost("${split("/", r.source)[0]}/16", 0) == "10.10.0.0"
      )
    ])
    error_message = "Every inbound rule must come from an NSG of this network or a /32 inside it (FR-009)."
  }

  assert {
    condition     = !anytrue([for r in oci_core_network_security_group_security_rule.this : r.direction == "INGRESS" && contains(["0.0.0.0/0", "::/0"], r.source)])
    error_message = "No inbound rule may come from the internet (constitution III)."
  }

  assert {
    condition     = alltrue([for r in oci_core_network_security_group_security_rule.this : r.stateless == false])
    error_message = "Every rule must be stateful."
  }
}

run "mysql_only_from_db_client" {
  command = plan

  assert {
    condition = length([for r in oci_core_network_security_group_security_rule.this : r
    if r.network_security_group_id == oci_core_network_security_group.this["mysql"].id]) == 1
    error_message = "The mysql group must hold exactly one rule (FR-008)."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.this["mysql-from-db-client"].direction == "INGRESS" &&
      oci_core_network_security_group_security_rule.this["mysql-from-db-client"].protocol == "6" &&
      oci_core_network_security_group_security_rule.this["mysql-from-db-client"].source == oci_core_network_security_group.this["db-client"].id &&
      oci_core_network_security_group_security_rule.this["mysql-from-db-client"].tcp_options[0].destination_port_range[0].min == 3306 &&
      oci_core_network_security_group_security_rule.this["mysql-from-db-client"].tcp_options[0].destination_port_range[0].max == 3306
    )
    error_message = "mysql must admit TCP 3306 from db-client only (FR-008)."
  }

  assert {
    condition = length([for r in oci_core_network_security_group_security_rule.this : r
    if r.network_security_group_id == oci_core_network_security_group.this["db-client"].id]) == 0
    error_message = "db-client is a membership marker and holds no rules."
  }
}

run "internal_talks_freely" {
  command = plan

  assert {
    condition = (
      oci_core_network_security_group_security_rule.this["internal-self"].protocol == "all" &&
      oci_core_network_security_group_security_rule.this["internal-self"].source == oci_core_network_security_group.this["internal"].id
    )
    error_message = "internal must allow all protocols from its own members (FR-007)."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.this["internal-egress"].direction == "EGRESS" &&
      oci_core_network_security_group_security_rule.this["internal-egress"].protocol == "all" &&
      oci_core_network_security_group_security_rule.this["internal-egress"].destination == "0.0.0.0/0"
    )
    error_message = "internal must allow outbound traffic so members can use the NAT and service gateways (FR-007)."
  }
}

# --- US4: bastion -------------------------------------------------------------------------------

run "bastion_closed" {
  command = plan

  assert {
    condition = (
      oci_bastion_bastion.this.bastion_type == "STANDARD" &&
      oci_bastion_bastion.this.name == "testbastion" &&
      oci_bastion_bastion.this.max_session_ttl_in_seconds == 10800 &&
      oci_bastion_bastion.this.target_subnet_id == oci_core_subnet.this["app"].id
    )
    error_message = "The bastion must be standard, named <env>bastion, capped at 3 h, in the app subnet (FR-011)."
  }

  assert {
    condition     = oci_bastion_bastion.this.client_cidr_block_allow_list == tolist(["192.0.2.1/32"])
    error_message = "The allow-list must equal the input."
  }

  assert {
    condition = (
      oci_core_network_security_group_security_rule.this["internal-ssh-bastion"].source == "10.10.1.10/32" &&
      oci_core_network_security_group_security_rule.this["internal-ssh-bastion"].tcp_options[0].destination_port_range[0].min == 22
    )
    error_message = "SSH must be allowed only from the bastion's private endpoint (FR-012)."
  }
}

# --- US5: valid uat- and dev-like inputs pass; every invalid range fails ------------------------

run "accepts_valid_ranges" {
  command = plan

  variables {
    env     = "uat"
    cidr    = "10.20.0.0/16"
    subnets = { app = { cidr = "10.20.1.0/24" } }
  }

  assert {
    condition     = length(oci_core_subnet.this) == 1
    error_message = "A one-subnet uat network must plan."
  }
}

run "accepts_dev_like_and_other_private_ranges" {
  command = plan

  variables {
    env     = "dev"
    cidr    = "172.16.0.0/20"
    subnets = { app = { cidr = "172.16.1.0/28" }, data = { cidr = "172.16.2.0/24" } }
  }

  assert {
    condition     = length(oci_core_subnet.this) == 2
    error_message = "Other private ranges and prefix bounds must be accepted."
  }
}

run "rejects_malformed_cidr" {
  command = plan
  variables {
    cidr = "10.10.0/16"
  }
  expect_failures = [var.cidr]
}

run "rejects_non_canonical_cidr" {
  command = plan
  variables {
    cidr = "10.10.1.5/16"
  }
  expect_failures = [var.cidr]
}

run "rejects_public_cidr" {
  command = plan
  variables {
    cidr    = "8.8.0.0/16"
    subnets = { app = { cidr = "8.8.1.0/24" } }
  }
  expect_failures = [var.cidr]
}

run "rejects_too_wide_network" {
  command = plan
  variables {
    cidr = "10.0.0.0/8"
  }
  expect_failures = [var.cidr]
}

run "rejects_too_narrow_network" {
  command = plan
  variables {
    cidr    = "10.10.0.0/28"
    subnets = { app = { cidr = "10.10.0.0/28" } }
  }
  expect_failures = [var.cidr]
}

run "rejects_subnet_outside_network" {
  command = plan
  variables {
    subnets = { app = { cidr = "10.11.1.0/24" } }
  }
  expect_failures = [var.subnets]
}

run "rejects_overlapping_subnets" {
  command = plan
  variables {
    subnets = { app = { cidr = "10.10.1.0/24" }, data = { cidr = "10.10.1.128/25" } }
  }
  expect_failures = [var.subnets]
}

run "rejects_too_wide_subnet" {
  command = plan
  variables {
    subnets = { app = { cidr = "10.10.16.0/20" } }
  }
  expect_failures = [var.subnets]
}

run "rejects_too_narrow_subnet" {
  command = plan
  variables {
    subnets = { app = { cidr = "10.10.1.0/29" } }
  }
  expect_failures = [var.subnets]
}

run "rejects_bad_subnet_key" {
  command = plan
  variables {
    subnets            = { App-1 = { cidr = "10.10.1.0/24" } }
    bastion_subnet_key = "App-1"
  }
  expect_failures = [var.subnets]
}

run "rejects_empty_subnets" {
  command = plan
  variables {
    subnets = {}
  }
  expect_failures = [var.subnets]
}

run "rejects_internet_bastion_allow_list" {
  command = plan
  variables {
    bastion_client_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.bastion_client_cidrs]
}

run "rejects_wide_bastion_allow_list" {
  command = plan
  variables {
    bastion_client_cidrs = ["10.0.0.0/16"]
  }
  expect_failures = [var.bastion_client_cidrs]
}

run "rejects_empty_bastion_allow_list" {
  command = plan
  variables {
    bastion_client_cidrs = []
  }
  expect_failures = [var.bastion_client_cidrs]
}

run "rejects_unknown_bastion_subnet" {
  command = plan
  variables {
    bastion_subnet_key = "nope"
  }
  expect_failures = [var.bastion_subnet_key]
}
