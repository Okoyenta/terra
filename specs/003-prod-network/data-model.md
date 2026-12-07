# Data Model: Prod Network

Entities are cloud objects created by `modules/network` and wired by `stacks/prod`. Every object
carries the freeform tags `env`, `stack` and `managed_by = "terra"`. Names follow `<env>-<kind>`,
except the bastion, `<env>bastion` (research R5, spec FR-018).

## Network (VCN)

| Field | Value / rule |
|---|---|
| name | `<env>-vcn` (`prod-vcn`) |
| compartment | `ai/<env>` (looked up by name) |
| cidr | input `cidr`; prod `10.10.0.0/16`; private, canonical, /16–/24 |
| dns_label | input `env` (`prod`), `^[a-z][a-z0-9]{0,14}$` |
| internet gateway | none (static check TERRA-OCI-003) |
| peering / DRG | none (static check TERRA-OCI-006) |

Has one each of: default security list (managed, empty), default route table (managed, empty),
default DHCP options (managed), NAT gateway, service gateway, bastion.
Has one or more subnets, one route table per subnet, and three NSGs.

## Subnet

| Field | Value / rule |
|---|---|
| key | map key = name (`app`, `data`) |
| name | `<env>-<key>` |
| cidr | inside the VCN, /24–/28, no overlap with sibling subnets; prod `10.10.1.0/24`, `10.10.2.0/24` |
| dns_label | key, `^[a-z][a-z0-9]{0,14}$` |
| prohibit_public_ip_on_vnic | `true` (TERRA-OCI-005) |
| prohibit_internet_ingress | `true` |
| route_table | its own `<env>-rt-<key>` |
| security_list_ids | `[default security list]` only |
| availability domain | none (regional) |

## Route table (per subnet)

| Rule | Destination | Destination type | Target |
|---|---|---|---|
| internet | `0.0.0.0/0` | `CIDR_BLOCK` | NAT gateway |
| oracle-services | services CIDR label (`all-<region>-services-in-oracle-services-network`) | `SERVICE_CIDR_BLOCK` | service gateway |

Exactly these two rules; no other route (FR-004).

## Gateways

| Gateway | Name | Rule |
|---|---|---|
| NAT | `<env>-nat` | `block_traffic = false`; one per network; prod holds the region's only one (R1) |
| Service | `<env>-sgw` | the "All … Services In Oracle Services Network" service, from `data.oci_core_services` |

## Default security list

| Field | Value |
|---|---|
| name | `<env>-default-sl` |
| manages | `vcn.default_security_list_id` |
| ingress rules | none |
| egress rules | none |

Lifecycle: created by the cloud with the VCN, taken over in the same apply, rules removed. A hand
added rule appears as a removal in the next plan (drift).

## Default route table

| Field | Value |
|---|---|
| name | `<env>-default-rt` |
| manages | `vcn.default_route_table_id` |
| route rules | none |
| used by | no subnet |

## Default DHCP options

| Field | Value |
|---|---|
| name | `<env>-default-dhcp` |
| manages | `vcn.default_dhcp_options_id` |
| DomainNameServer | `VcnLocalPlusInternet` |
| SearchDomain | `<Network.dns_label>.oraclevcn.com` |

Lifecycle for both: created by the cloud with the VCN and taken over in the same apply, with values
equal to what the cloud set, except that the route table stays empty. A hand change shows as drift.

## Network security group

| Key | Name | Rules |
|---|---|---|
| `internal` | `<env>-nsg-internal` | IN all protocols from `internal`; IN TCP 22 from `<bastion private IP>/32`; OUT all protocols to `0.0.0.0/0` |
| `db-client` | `<env>-nsg-db-client` | none (membership marker) |
| `mysql` | `<env>-nsg-mysql` | IN TCP 3306 from `db-client` |

Rule invariants (tested): every ingress source is an NSG of this network, or a `/32` inside the
VCN; no source is `0.0.0.0/0` or `::/0`; every rule is stateful. Membership: assigned by the server
brief (`internal` for every server; `db-client` for `app` and `workers` only) and the database
brief (`mysql`).

## Bastion

| Field | Value / rule |
|---|---|
| name | `<env>bastion` (`prodbastion`); letters and digits only (confirmed, research R5) |
| type | `STANDARD` (as OCI stores it; lower-case forces replacement) |
| target subnet | the `app` subnet (input `bastion_subnet_key`, default `app`) |
| client_cidr_block_allow_list | input; prod `["192.0.2.1/32"]`; ≥1 entry, each valid IPv4, prefix ≥ /24, never `/0` |
| max_session_ttl_in_seconds | 10800 |
| sessions | none in code (TERRA-OCI-007); break-glass uses port-forwarding sessions |

States: allow-list **closed** (placeholder) → **open** (owner's `/32`, by PR during an incident) →
**closed** (revert PR). Sessions exist only during an incident and expire after at most 3 hours.

## Module inputs (validation summary)

| Input | Type | Rule |
|---|---|---|
| `env` | string | `^[a-z][a-z0-9]{0,14}$` |
| `compartment_id` | string | starts `ocid1.compartment.` |
| `cidr` | string | IPv4, canonical, private, /16–/24 |
| `subnets` | map(object({ cidr = string })) | ≥1; keys `^[a-z][a-z0-9]{0,14}$`; each canonical, /24–/28, inside `cidr`, pairwise non-overlapping |
| `bastion_subnet_key` | string | a key of `subnets` |
| `bastion_client_cidrs` | list(string) | ≥1; each IPv4 CIDR, prefix 24–32, not `/0` |
| `tags` | map(string) | contains `env`, `stack`; `managed_by = "terra"` added by the module |
